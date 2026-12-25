#!/usr/bin/env python3
"""Lists the merged pull requests from outside contributors since a tag, for CHANGELOG credits.

    ./Scripts/contributor_credits.py                 since the newest release tag
    ./Scripts/contributor_credits.py --since v1.2.3  since a named tag
    ./Scripts/contributor_credits.py --repo owner/name
    ./Scripts/contributor_credits.py --check README.md CHANGELOG.md
                                                     fail when an outside merged-PR author is
                                                     not thanked in both files
    ./Scripts/contributor_credits.py --agree README.md CHANGELOG.md
                                                     offline: fail when the README names someone
                                                     the CHANGELOG does not, or twice

Prints one line per pull request: `- @login: title (#number, url)`. A contributor is anyone
GitHub does not report as the repository's owner, a member or a collaborator, and not a bot.
Needs the `gh` CLI, signed in.
"""
import argparse
import json
import re
import subprocess
import sys

INSIDERS = {"OWNER", "MEMBER", "COLLABORATOR"}


def run(*command: str) -> str:
    """Returns a command's output, or exits with its error."""
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(f"error: {' '.join(command)}\n{result.stderr.strip()}")
    return result.stdout


def outside_pulls(pulls: list[dict], since: str) -> list[dict]:
    """Keeps merged pull requests from outside people merged after `since`, oldest first."""
    kept = [
        pull
        for pull in pulls
        if pull.get("mergedAt")
        and pull["mergedAt"] > since
        and pull.get("authorAssociation") not in INSIDERS
        and not pull["author"].get("is_bot", False)
        and pull["author"].get("login")
    ]
    return sorted(kept, key=lambda pull: pull["mergedAt"])


def render(pulls: list[dict]) -> str:
    """One credit line per pull request."""
    return "\n".join(
        f"- @{p['author']['login']}: {' '.join(p['title'].split())} (#{p['number']}, {p['url']})"
        for p in pulls
    )


MARKER = "contributors so far:"


def readme_logins(text: str) -> list[str]:
    """The logins in the README's 'contributors so far' sentence, in order."""
    flat = " ".join(text.split())
    start = flat.lower().find(MARKER)
    if start < 0:
        return []
    end = flat.find(". Every", start)
    block = flat[start:end if end > 0 else len(flat)]
    return re.findall(r"@([A-Za-z0-9][A-Za-z0-9-]*)", block)


def changelog_logins(text: str) -> set[str]:
    """Every login the CHANGELOG names, lower-cased."""
    return {m.lower() for m in re.findall(r"@([A-Za-z0-9][A-Za-z0-9-]*)", text)}


def agreement_problems(readme: str, changelog: str) -> list[str]:
    """What is wrong between the two documents, without asking GitHub."""
    named = readme_logins(readme)
    if not named:
        return ["README.md has no 'Merged contributors so far:' list"]
    lowered = [n.lower() for n in named]
    problems = [f"README.md names @{n} more than once"
                for n in sorted({n for n in lowered if lowered.count(n) > 1})]
    in_log = changelog_logins(changelog)
    problems += [f"CHANGELOG.md does not name @{n}, whom README.md thanks"
                 for n in named if n.lower() not in in_log]
    return problems


def missing_problems(pulls: list[dict], readme: str, changelog: str) -> list[str]:
    """Merged-PR authors the README or CHANGELOG does not thank."""
    in_readme = {n.lower() for n in readme_logins(readme)}
    in_log = changelog_logins(changelog)
    problems = []
    for login in sorted({p["author"]["login"] for p in outside_pulls(pulls, "")}):
        if login.lower() not in in_readme:
            problems.append(f"README.md does not thank @{login}, who has a merged pull request")
        if login.lower() not in in_log:
            problems.append(f"CHANGELOG.md does not thank @{login}, who has a merged pull request")
    return problems


def merged_pulls(name: str, since_day: str) -> list[dict]:
    """Merged pull requests on or after a day (YYYY-MM-DD), with author and association."""
    query = f"repo:{name} is:pr is:merged merged:>={since_day}"
    pages = run("gh", "api", "--paginate", "--slurp", "-X", "GET", "search/issues",
                "-f", f"q={query}", "-f", "per_page=100")
    return [
        {
            "number": p["number"],
            "title": p["title"],
            "url": p["html_url"],
            "author": {"login": p["user"]["login"], "is_bot": p["user"]["type"] == "Bot"},
            "authorAssociation": p["author_association"],
            "mergedAt": p["pull_request"]["merged_at"],
        }
        for page in json.loads(pages)
        for p in page["items"]
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description="List merged outside pull requests since a tag.")
    parser.add_argument("--since", help="a tag name; default is the newest release tag")
    parser.add_argument("--repo", help="owner/name; default is the current repository")
    parser.add_argument("--check", nargs=2, metavar=("README", "CHANGELOG"),
                        help="fail when an outside merged-PR author is not thanked in both")
    parser.add_argument("--agree", nargs=2, metavar=("README", "CHANGELOG"),
                        help="offline: fail when the two files disagree")
    args = parser.parse_args()
    if args.agree:
        found = agreement_problems(*(open(f).read() for f in args.agree))
        for line in found:
            print(line, file=sys.stderr)
        return 1 if found else 0
    repo = args.repo or "{owner}/{repo}"

    name = repo if args.repo else run("gh", "repo", "view", "--json", "nameWithOwner",
                                      "--jq", ".nameWithOwner").strip()
    if args.check:
        found = missing_problems(merged_pulls(name, "2000-01-01"),
                                 *(open(f).read() for f in args.check))
        for line in found:
            print(line, file=sys.stderr)
        return 1 if found else 0
    tag = args.since or run(
        "gh", "api", f"repos/{repo}/releases/latest", "--jq", ".tag_name",
    ).strip()
    if not tag:
        sys.exit("error: no release found; pass --since <tag>")
    tag_date = run("gh", "api", f"repos/{repo}/commits/{tag}",
                   "--jq", ".commit.committer.date").strip()
    # The search API takes the date filter, so a repository with thousands of closed pull
    # requests is not paged through; it is also where the author's association is reported.
    pulls = merged_pulls(name, tag_date[:10])
    print(render(outside_pulls(pulls, tag_date)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
