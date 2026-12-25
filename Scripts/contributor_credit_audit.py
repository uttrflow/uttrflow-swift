#!/usr/bin/env python3
"""Fails when someone with work merged here is not thanked by name.

README.md names every outside contributor after "Merged contributors so far:", and
CHANGELOG.md names each of them as `@login`. Offline (the default, part of `make verify`)
this checks the two documents agree. With `--github` it also asks GitHub for the repository's
contributors and fails on any login missing from the README; run it before cutting a release
(`make credit-audit`).

Usage: contributor_credit_audit.py [--github] [--self-test]
"""

import re
import subprocess
import sys
from pathlib import Path

REPO = "uttrflow/uttrflow-swift"
# Accounts that are not outside contributors: the maintainer, our own tooling and bots.
NOT_CREDITED = {"naveen-bhatt", "paperclip-paperclip"}
MARKER = "Merged\ncontributors so far:"


def readme_logins(text: str) -> list[str]:
    flat = re.sub(r"[ \t]*\n[ \t]*", "\n", text)
    start = flat.find(MARKER)
    if start < 0:
        return []
    end = flat.find(". Every", start)
    block = flat[start:end if end > 0 else len(flat)]
    return re.findall(r"@([A-Za-z0-9][A-Za-z0-9-]*)", block)


def changelog_logins(text: str) -> set[str]:
    return {m.lower() for m in re.findall(r"@([A-Za-z0-9][A-Za-z0-9-]*)", text)}


def problems(readme: str, changelog: str, contributors: list[str] | None) -> list[str]:
    named = readme_logins(readme)
    out = []
    if not named:
        return ["README.md has no 'Merged contributors so far:' list"]
    lowered = [n.lower() for n in named]
    for dup in sorted({n for n in lowered if lowered.count(n) > 1}):
        out.append(f"README.md names @{dup} more than once")
    in_log = changelog_logins(changelog)
    for n in named:
        if n.lower() not in in_log:
            out.append(f"CHANGELOG.md does not name @{n}, who README.md thanks")
    for c in contributors or []:
        if c.lower() in NOT_CREDITED or c.endswith("[bot]"):
            continue
        if c.lower() not in lowered:
            out.append(f"README.md does not name @{c}, a GitHub contributor")
    return out


def github_contributors() -> list[str]:
    raw = subprocess.run(
        ["gh", "api", f"repos/{REPO}/contributors", "--paginate", "--jq", ".[].login"],
        capture_output=True, text=True, check=True).stdout
    return raw.split()


def self_test() -> None:
    readme = "Merged\ncontributors so far: @a, @B-b and @c. Every merged\n"
    log = "thanks @A @b-b @c"
    assert readme_logins(readme) == ["a", "B-b", "c"]
    assert problems(readme, log, ["a", "dependabot[bot]", "naveen-bhatt"]) == []
    assert problems(readme, log, ["d"]) == ["README.md does not name @d, a GitHub contributor"]
    assert problems(readme, "@a @c", None) == ["CHANGELOG.md does not name @B-b, who README.md thanks"]
    assert problems("no list", log, None) != []
    assert problems("Merged\ncontributors so far: @a and @A. Every", "@a", None) == [
        "README.md names @a more than once"]
    print("contributor_credit_audit: self-test passed")


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        self_test()
        return 0
    root = Path(__file__).resolve().parent.parent
    found = problems((root / "README.md").read_text(), (root / "CHANGELOG.md").read_text(),
                     github_contributors() if "--github" in argv else None)
    if found:
        print("contributor_credit_audit: FAILED\n  " + "\n  ".join(found), file=sys.stderr)
        print("Add the login to README.md ('Merged contributors so far') and CHANGELOG.md.",
              file=sys.stderr)
        return 1
    print("contributor_credit_audit: every credited contributor is named in README.md and CHANGELOG.md")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
