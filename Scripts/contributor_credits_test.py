#!/usr/bin/env python3
"""Proves contributor_credits keeps outside merged pull requests and drops everyone else."""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import contributor_credits as credits  # noqa: E402


def pull(number, login, association, merged="2026-12-20T10:00:00Z", bot=False, title="Fix a typo"):
    return {
        "number": number,
        "title": title,
        "url": f"https://example.com/pull/{number}",
        "author": {"login": login, "is_bot": bot},
        "authorAssociation": association,
        "mergedAt": merged,
    }


SINCE = "2026-12-14T00:00:00Z"
pulls = [
    pull(1, "outsider-b", "CONTRIBUTOR", merged="2026-12-22T09:00:00Z", title="Add  a\ttest"),
    pull(2, "outsider-a", "FIRST_TIME_CONTRIBUTOR"),
    pull(3, "owner-x", "OWNER"),
    pull(4, "member-x", "MEMBER"),
    pull(5, "collab-x", "COLLABORATOR"),
    pull(6, "bot-x", "NONE", bot=True),
    pull(7, "outsider-c", "CONTRIBUTOR", merged=None),
    pull(8, "outsider-d", "CONTRIBUTOR", merged="2026-12-01T00:00:00Z"),
]

kept = credits.outside_pulls(pulls, SINCE)
assert [p["number"] for p in kept] == [2, 1], kept
assert credits.render(kept) == (
    "- @outsider-a: Fix a typo (#2, https://example.com/pull/2)\n"
    "- @outsider-b: Add a test (#1, https://example.com/pull/1)"
), credits.render(kept)
assert credits.render([]) == ""
README = "Thanks.\nMerged contributors so far: @a, @B-b and @c. Every one\nis named."
LOG = "thanks @A @b-b @c"
assert credits.readme_logins(README) == ["a", "B-b", "c"]
assert credits.agreement_problems(README, LOG) == []
assert credits.agreement_problems(README, "@a @c") == [
    "CHANGELOG.md does not name @B-b, whom README.md thanks"]
assert credits.agreement_problems("no list", LOG) != []
assert credits.agreement_problems("contributors so far: @a and @A. Every", "@a") == [
    "README.md names @a more than once"]
assert credits.missing_problems(pulls, "contributors so far: @outsider-a, @OUTSIDER-b and @outsider-d.", "@outsider-a @outsider-b @outsider-d") == []
assert credits.missing_problems(pulls, "contributors so far: @outsider-a and @outsider-d.", "@outsider-a @outsider-b @outsider-d") == [
    "README.md does not thank @outsider-b, who has a merged pull request"]
assert credits.missing_problems(pulls, "contributors so far: @outsider-a, @outsider-b and @outsider-d.", "@outsider-a @outsider-d") == [
    "CHANGELOG.md does not thank @outsider-b, who has a merged pull request"]

# The real documents agree, offline.
root = pathlib.Path(__file__).resolve().parent.parent
real = credits.agreement_problems((root / "README.md").read_text(), (root / "CHANGELOG.md").read_text())
assert real == [], real
print("contributor_credits: ok")
