#!/usr/bin/env python3
"""Lists open pull requests from outside contributors that are waiting for a maintainer.

    ./Scripts/unanswered_prs.py --repo owner/name              waiting 48 hours or more
    ./Scripts/unanswered_prs.py --repo owner/name --hours 0    waiting at all

Prints Markdown for a job summary, longest wait first, without drafts and bots. The wait starts
when the pull request opens or at its newest commit, whichever is later, and any later comment or
review from a maintainer ends it. GitHub's REST API gives no push time, so the commit's own date
stands in for it: a commit made before a reply and pushed after it does not restart the wait.

A maintainer is anyone GitHub reports as the owner, a member or a collaborator, and any code owner:
GitHub reports a member whose membership is private as a contributor. Needs the `gh` CLI, signed in.
"""
import argparse
import datetime as dt
import json
import re
import sys
from pathlib import Path

from contributor_credits import INSIDERS, run

CODEOWNERS = Path(__file__).resolve().parent.parent / ".github" / "CODEOWNERS"


def code_owners(text: str) -> set[str]:
    """The logins a CODEOWNERS file names, in lower case."""
    rules = " ".join(line.split("#")[0] for line in text.splitlines())
    return {name.lower() for name in re.findall(r"(?<!\S)@(\S+)", rules)}


def is_bot(item: dict) -> bool:
    return (item["user"] or {}).get("type") == "Bot"


def is_maintainer(item: dict, owners: set[str]) -> bool:
    login = (item["user"] or {}).get("login", "")
    return item["author_association"] in INSIDERS or login.lower() in owners


def is_outside(pull: dict, owners: set[str]) -> bool:
    return not (pull["draft"] or is_bot(pull) or is_maintainer(pull, owners))


def unanswered(
    pulls: list[dict], owners: set[str], hours: float, now: dt.datetime
) -> list[tuple[dict, dt.timedelta]]:
    """Each outside pull request that has waited `hours`, with its wait, longest first."""
    waiting = []
    for pull in pulls:
        if not is_outside(pull, owners):
            continue
        pushed_at = pull["pushed_at"]
        since = pull["created_at"]
        if pushed_at <= f"{now:%Y-%m-%dT%H:%M:%SZ}":
            since = max(since, pushed_at)
        if any(
            reply["created_at"] > since and is_maintainer(reply, owners) and not is_bot(reply)
            for reply in pull["replies"]
        ):
            continue
        wait = now - dt.datetime.fromisoformat(since.replace("Z", "+00:00"))
        if wait >= dt.timedelta(hours=hours):
            waiting.append((pull, wait))
    return sorted(waiting, key=lambda entry: entry[1], reverse=True)


def render(waiting: list[tuple[dict, dt.timedelta]], hours: float) -> str:
    """The job summary, with each title's Markdown escaped."""
    lines = ["## Outside pull requests waiting for a maintainer", ""]
    if not waiting:
        return "\n".join([*lines, f"No open pull request has waited {hours:g} hours or more."])
    lines += ["| Waiting | Pull request | Author |", "|---|---|---|"]
    for pull, wait in waiting:
        title = re.sub(r"([\\`*_{}\[\]()#|<>!~&])", r"\\\1", " ".join(pull["title"].split()))
        login = (pull["user"] or {}).get("login", "ghost")
        lines.append(
            f"| {wait.days} days {wait.seconds // 3600} hours "
            f"| [#{pull['number']}]({pull['html_url']}) {title} | {login} |"
        )
    return "\n".join(lines)


def fetch(repo: str, path: str) -> list[dict]:
    """Every item of a paged list in the repository."""
    pages = run("gh", "api", "--paginate", "--slurp", f"repos/{repo}/{path}")
    return [item for page in json.loads(pages) for item in page]


def with_activity(repo: str, pull: dict) -> dict:
    """The pull request with its newest commit's time and everyone's comments and reviews."""
    number = pull["number"]
    commit = json.loads(run("gh", "api", f"repos/{repo}/commits/{pull['head']['sha']}"))
    reviews = [
        {**review, "created_at": review["submitted_at"]}
        for review in fetch(repo, f"pulls/{number}/reviews?per_page=100")
        if review.get("submitted_at")
    ]
    comments = fetch(repo, f"issues/{number}/comments?per_page=100")
    pushed_at = commit["commit"]["committer"]["date"]
    return {**pull, "pushed_at": pushed_at, "replies": comments + reviews}


def main() -> int:
    parser = argparse.ArgumentParser(description="List outside pull requests nobody has answered.")
    parser.add_argument("--repo", required=True, help="owner/name")
    parser.add_argument("--hours", type=float, default=48, help="the shortest wait to list")
    args = parser.parse_args()

    owners = code_owners(CODEOWNERS.read_text(encoding="utf-8"))
    pulls = [
        with_activity(args.repo, pull)
        for pull in fetch(args.repo, "pulls?state=open&per_page=100")
        if is_outside(pull, owners)
    ]
    now = dt.datetime.now(dt.timezone.utc)
    print(render(unanswered(pulls, owners, args.hours, now), args.hours))
    return 0


if __name__ == "__main__":
    sys.exit(main())
