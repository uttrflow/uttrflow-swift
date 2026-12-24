#!/usr/bin/env python3
"""Lists the merged pull requests from outside contributors since a tag, for CHANGELOG credits.

    ./Scripts/contributor_credits.py                 since the newest release tag
    ./Scripts/contributor_credits.py --since v1.2.3  since a named tag
    ./Scripts/contributor_credits.py --repo owner/name
    ./Scripts/contributor_credits.py --readme        rewrite the README's contributor list

Prints one line per pull request: `- @login: title (#number, url)`. A contributor is anyone
GitHub does not report as the repository's owner, a member or a collaborator, and not a bot.
With `--readme` it lists every outside author with a merged pull request, ever, and rewrites the
sentence between the `contributors:start` and `contributors:end` markers in README.md. Only
public logins are read; no email or git author name is used. Needs the `gh` CLI, signed in.
"""
import argparse
import json
import pathlib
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


START, END = "<!-- contributors:start -->", "<!-- contributors:end -->"


def logins_in_order(pulls: list[dict]) -> list[str]:
    """Each outside author once, in the order of their first merged pull request."""
    seen: list[str] = []
    for pull in outside_pulls(pulls, ""):
        login = pull["author"]["login"]
        if login not in seen:
            seen.append(login)
    return seen


def readme_sentence(logins: list[str]) -> str:
    """The sentence naming every contributor, or an empty string for none."""
    if not logins:
        return ""
    names = [f"@{login}" for login in logins]
    who = names[0] if len(names) == 1 else ", ".join(names[:-1]) + f" and {names[-1]}"
    return f"Merged contributors so far: {who}."


def replace_block(readme: str, sentence: str) -> str:
    """Puts `sentence` between the markers; exits if the README has no markers."""
    pattern = re.compile(re.escape(START) + r".*?" + re.escape(END), re.S)
    if not pattern.search(readme):
        sys.exit(f"error: README.md has no {START} ... {END} block")
    return pattern.sub(lambda _: f"{START}\n{sentence}\n{END}", readme, count=1)


def fetch_pulls(name: str, query: str) -> list[dict]:
    """Merged pull requests matching a search query, in the shape `outside_pulls` reads."""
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
    parser.add_argument("--readme", action="store_true",
                        help="rewrite the contributor list in README.md from all merged pull requests")
    args = parser.parse_args()
    repo = args.repo or "{owner}/{repo}"

    if args.readme:
        name = repo if args.repo else run("gh", "repo", "view", "--json", "nameWithOwner",
                                          "--jq", ".nameWithOwner").strip()
        pulls = fetch_pulls(name, f"repo:{name} is:pr is:merged")
        path = pathlib.Path(__file__).resolve().parent.parent / "README.md"
        path.write_text(replace_block(path.read_text(), readme_sentence(logins_in_order(pulls))))
        return 0

    tag = args.since or run(
        "gh", "api", f"repos/{repo}/releases/latest", "--jq", ".tag_name",
    ).strip()
    if not tag:
        sys.exit("error: no release found; pass --since <tag>")
    tag_date = run("gh", "api", f"repos/{repo}/commits/{tag}",
                   "--jq", ".commit.committer.date").strip()
    # The search API takes the date filter, so a repository with thousands of closed pull
    # requests is not paged through; it is also where the author's association is reported.
    name = repo if args.repo else run("gh", "repo", "view", "--json", "nameWithOwner",
                                      "--jq", ".nameWithOwner").strip()
    query = f"repo:{name} is:pr is:merged merged:>={tag_date[:10]}"
    pulls = fetch_pulls(name, query)
    print(render(outside_pulls(pulls, tag_date)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
