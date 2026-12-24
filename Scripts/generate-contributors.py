#!/usr/bin/env python3
"""Writes Docs/contributors.json: everyone with a merged pull request named in CHANGELOG.md.

The changelog holds PR and issue numbers but no names, so each `#NNNN` is looked up in the
public GitHub REST API. A number that is an issue is skipped and remembered so a rerun does not
ask again. A pull request that is not merged is left out for now and asked about again next run,
so one that is reopened and merged is picked up. Bots and logins listed in
Scripts/contributors_exclude.txt are left out. Only outside contributors are credited: the
filter is the one in Scripts/contributor_credits.py, so the repository's owner, members and
collaborators are left out. Only public profile fields are kept: login, profile URL and avatar
URL; no display names.

    ./Scripts/generate-contributors.py            update Docs/contributors.json and the README block
    ./Scripts/generate-contributors.py --check    exit 1 if either would change, write nothing

The README block sits between `<!-- contributors:start -->` and `<!-- contributors:end -->` and is
rebuilt from the JSON: GitHub logins and public avatars only, newest first, never hand-edited.

Set GITHUB_TOKEN to raise the API rate limit; it is optional and never written anywhere.
The output has no timestamps, so a second run on the same inputs gives an identical file.
"""
import argparse
import importlib.util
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
CHANGELOG = ROOT / "CHANGELOG.md"
README = ROOT / "README.md"
BLOCK = re.compile(r"(<!-- contributors:start -->\n).*?(<!-- contributors:end -->)", re.DOTALL)
AVATAR_LIMIT = 150
AVATAR_CAP = 300
API = "https://api.github.com"
# One home for who counts as an outside contributor: the changelog credit script's filter.
_credits = importlib.util.spec_from_file_location(
    "contributor_credits", ROOT / "Scripts" / "contributor_credits.py")
credits = importlib.util.module_from_spec(_credits)
_credits.loader.exec_module(credits)
VERSION_HEADING = re.compile(r"^## \[([^\]]+)\]", re.MULTILINE)
NUMBER = re.compile(r"#(\d{2,6})\b")
LINK_DEFINITION = re.compile(r"^\[[^\]]+\]: ", re.MULTILINE)


def changelog_numbers(text: str) -> dict[int, str]:
    """Maps each `#NNNN` to the version heading it first appears under (`Unreleased` for none)."""
    text = text[: LINK_DEFINITION.search(text).start()] if LINK_DEFINITION.search(text) else text
    found: dict[int, str] = {}
    headings = list(VERSION_HEADING.finditer(text))
    first = headings[0].start() if headings else len(text)
    for match in NUMBER.finditer(text[:first]):
        found.setdefault(int(match.group(1)), "Unreleased")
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


def build(numbers: dict[int, str], previous: dict, exclude: set[str], get=github_get) -> dict:
    """Builds the document; `get` is the API call, replaced by a recorded fixture in tests."""
    known: dict[int, dict] = {}
    for person in previous.get("contributors", []):
        for pr in person["prs"]:
            known[pr["number"]] = {"user": person, "pr": pr}
    skipped = set(previous.get("skippedPullRequests", []))

    people: dict[str, dict] = {}
    for number in sorted(numbers):
        if number in skipped:
            continue
        if number in known:
            entry = known[number]
            user, pr = entry["user"], dict(entry["pr"], version=numbers[number])
            login, profile, avatar = user["login"], user["profileUrl"], user["avatarUrl"]
        else:
            data = get(f"/repos/{REPO}/pulls/{number}")
            if data is None:
                skipped.add(number)
                continue
            if not data.get("merged_at"):
                continue
            author = data["user"]
            if (author.get("type") == "Bot" or author["login"].lower().endswith("[bot]")
                    or data.get("author_association") in credits.INSIDERS):
                skipped.add(number)
                continue
            login = author["login"]
            if login.lower() in exclude:
                continue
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
            {"login": login, "profileUrl": profile, "avatarUrl": avatar, "prs": []},
        )
        person["prs"].append(pr)

    contributors = sorted(
        people.values(), key=lambda p: (min(pr["mergedAt"] for pr in p["prs"]), p["login"].lower())
    )
    for person in contributors:
        person["prs"].sort(key=lambda pr: (pr["mergedAt"], pr["number"]), reverse=True)
    return {"contributors": contributors, "skippedPullRequests": sorted(skipped)}


def render(document: dict) -> str:
    return json.dumps(document, indent=2, ensure_ascii=False) + "\n"


def readme_block(document: dict) -> str:
    """The README's contributors section body: count, avatar row, linked names, call to action."""
    people = list(reversed(document["contributors"]))
    count = len(people)
    lines = ["## Contributors", ""]
    if count:
        noun = "person has" if count == 1 else "people have"
        lines += [f"{count} {noun} shipped changes to Uttrflow. Thank you.", ""]
        shown = people[:AVATAR_LIMIT] if count > AVATAR_CAP else people
        avatars = " ".join(
            f'<a href="{p["profileUrl"]}"><img src="{p["avatarUrl"].split("?")[0]}?s=64" '
            f'width="32" height="32" alt="{p["login"]}"></a>'
            for p in shown
        )
        lines += [f"<p>{avatars}</p>", ""]
        names = ", ".join(f"[{p['login']}]({p['profileUrl']})" for p in people)
        lines += [f"<details><summary>All {count} names</summary>", "", names, "", "</details>", ""]
    lines.append("Want to be here? See [CONTRIBUTING.md](CONTRIBUTING.md); good first issues are labelled.")
    return "\n".join(lines) + "\n"


def update_readme(text: str, document: dict) -> str:
    """Returns the README with its marked block replaced; text without the markers is an error."""
    if not BLOCK.search(text):
        raise SystemExit("README.md has no <!-- contributors:start --> ... <!-- contributors:end --> block")
    body = readme_block(document)
    return BLOCK.sub(lambda m: m.group(1) + body + m.group(2), text, count=1)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Docs/contributors.json from CHANGELOG.md.")
    parser.add_argument("--check", action="store_true", help="fail if the file is out of date, write nothing")
    args = parser.parse_args()

    previous = json.loads(OUTPUT.read_text(encoding="utf-8")) if OUTPUT.exists() else {}
    numbers = changelog_numbers(CHANGELOG.read_text(encoding="utf-8"))
    document = build(numbers, previous, read_logins(EXCLUDE))
    text = render(document)
    readme = README.read_text(encoding="utf-8")
    readme_new = update_readme(readme, document)
    if args.check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != text or readme != readme_new:
            print("Docs/contributors.json or the README contributors block is out of date: "
                  "run ./Scripts/generate-contributors.py", file=sys.stderr)
            return 1
        return 0
    OUTPUT.write_text(text, encoding="utf-8")
    README.write_text(readme_new, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
