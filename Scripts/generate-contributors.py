#!/usr/bin/env python3
"""Writes Docs/contributors.json: everyone with a merged pull request named in CHANGELOG.md.

The changelog holds PR and issue numbers but no names, so each `#NNNN` is looked up in the
public GitHub REST API. A number that is an issue, or a pull request that was closed unmerged,
is skipped and remembered so a rerun does not ask again. Bots and logins listed in
Scripts/contributors_exclude.txt are left out; logins in Scripts/contributors_maintainers.txt
are marked `maintainer` so the page can group them. Only public profile fields are kept:
login, display name, profile URL and avatar URL.

    ./Scripts/generate-contributors.py            update Docs/contributors.json
    ./Scripts/generate-contributors.py --check    exit 1 if the file would change, write nothing

Set GITHUB_TOKEN to raise the API rate limit; it is optional and never written anywhere.
The output has no timestamps, so a second run on the same inputs gives an identical file.
"""
import argparse
import json
import os
import pathlib
import re
import sys
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO = "uttrflow/uttrflow-swift"
OUTPUT = ROOT / "Docs" / "contributors.json"
EXCLUDE = ROOT / "Scripts" / "contributors_exclude.txt"
MAINTAINERS = ROOT / "Scripts" / "contributors_maintainers.txt"
CHANGELOG = ROOT / "CHANGELOG.md"
API = "https://api.github.com"
VERSION_HEADING = re.compile(r"^## \[([^\]]+)\]", re.MULTILINE)
NUMBER = re.compile(r"#(\d{2,6})\b")
LINK_DEFINITION = re.compile(r"^\[[^\]]+\]: ", re.MULTILINE)


def changelog_numbers(text: str) -> dict[int, str]:
    """Maps each `#NNNN` to the version heading it first appears under (`Unreleased` for none)."""
    text = text[: LINK_DEFINITION.search(text).start()] if LINK_DEFINITION.search(text) else text
    found: dict[int, str] = {}
    headings = list(VERSION_HEADING.finditer(text))
    for index, heading in enumerate(headings):
        end = headings[index + 1].start() if index + 1 < len(headings) else len(text)
        for match in NUMBER.finditer(text[heading.end():end]):
            found.setdefault(int(match.group(1)), heading.group(1))
    return found


def read_logins(path: pathlib.Path) -> set[str]:
    if not path.exists():
        return set()
    lines = (line.split("#", 1)[0].strip() for line in path.read_text(encoding="utf-8").splitlines())
    return {line.lower() for line in lines if line}


def github_get(path: str):
    """Returns the decoded JSON for an API path, or None when GitHub says 404."""
    request = urllib.request.Request(API + path, headers={"Accept": "application/vnd.github+json"})
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise


def build(numbers: dict[int, str], previous: dict, exclude: set[str], maintainers: set[str], get=github_get) -> dict:
    """Builds the document; `get` is the API call, replaced by a recorded fixture in tests."""
    known: dict[int, dict] = {}
    for person in previous.get("contributors", []):
        for pr in person["prs"]:
            known[pr["number"]] = {"user": person, "pr": pr}
    skipped = set(previous.get("notMergedPullRequests", []))

    people: dict[str, dict] = {}
    for number in sorted(numbers):
        if number in skipped:
            continue
        if number in known:
            entry = known[number]
            user, pr = entry["user"], entry["pr"]
            login, name, profile, avatar = user["login"], user["name"].strip(), user["profileUrl"], user["avatarUrl"]
        else:
            data = get(f"/repos/{REPO}/pulls/{number}")
            if data is None or not data.get("merged_at"):
                if data is None or data.get("state") == "closed":
                    skipped.add(number)
                continue
            author = data["user"]
            if author.get("type") == "Bot" or author["login"].lower().endswith("[bot]"):
                skipped.add(number)
                continue
            login = author["login"]
            if login.lower() in exclude:
                continue
            profile_data = get(f"/users/{login}") or {}
            name = (profile_data.get("name") or "").strip()
            profile, avatar = author["html_url"], author["avatar_url"]
            pr = {
                "number": number,
                "title": data["title"],
                "url": data["html_url"],
                "version": numbers[number],
                "mergedAt": data["merged_at"],
            }
        if login.lower() in exclude:
            continue
        person = people.setdefault(
            login,
            {"login": login, "name": name, "profileUrl": profile, "avatarUrl": avatar,
             "maintainer": login.lower() in maintainers, "prs": []},
        )
        person["prs"].append(pr)

    contributors = sorted(
        people.values(), key=lambda p: (min(pr["mergedAt"] for pr in p["prs"]), p["login"].lower())
    )
    for person in contributors:
        person["prs"].sort(key=lambda pr: (pr["mergedAt"], pr["number"]), reverse=True)
    return {"contributors": contributors, "notMergedPullRequests": sorted(skipped)}


def render(document: dict) -> str:
    return json.dumps(document, indent=2, ensure_ascii=False) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Docs/contributors.json from CHANGELOG.md.")
    parser.add_argument("--check", action="store_true", help="fail if the file is out of date, write nothing")
    args = parser.parse_args()

    previous = json.loads(OUTPUT.read_text(encoding="utf-8")) if OUTPUT.exists() else {}
    numbers = changelog_numbers(CHANGELOG.read_text(encoding="utf-8"))
    text = render(build(numbers, previous, read_logins(EXCLUDE), read_logins(MAINTAINERS)))
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != text:
            print("Docs/contributors.json is out of date: run ./Scripts/generate-contributors.py", file=sys.stderr)
            return 1
        return 0
    OUTPUT.write_text(text, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
