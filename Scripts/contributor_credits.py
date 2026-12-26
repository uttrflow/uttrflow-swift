#!/usr/bin/env python3
"""Lists the merged pull requests from outside contributors since a tag, for CHANGELOG credits.

    ./Scripts/contributor_credits.py                 since the newest release tag
    ./Scripts/contributor_credits.py --since v1.2.3  since a named tag
    ./Scripts/contributor_credits.py --repo owner/name

Prints one line per pull request: `- @login: title (#number, url)`. A contributor is anyone
GitHub does not report as the repository's owner, a member or a collaborator, and not a bot.
Needs the `gh` CLI, signed in.
"""
import argparse
import json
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


def main() -> int:
    parser = argparse.ArgumentParser(description="List merged outside pull requests since a tag.")
    parser.add_argument("--since", help="a tag name; default is the newest release tag")
    parser.add_argument("--repo", help="owner/name; default is the current repository")
    args = parser.parse_args()
    repo = args.repo or "{owner}/{repo}"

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
    pages = run("gh", "api", "--paginate", "--slurp", "-X", "GET", "search/issues",
                "-f", f"q={query}", "-f", "per_page=100")
    pulls = [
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
    print(render(outside_pulls(pulls, tag_date)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
