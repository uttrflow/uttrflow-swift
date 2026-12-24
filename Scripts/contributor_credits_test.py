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

assert credits.logins_in_order(pulls) == ["outsider-d", "outsider-a", "outsider-b"]
assert credits.readme_sentence([]) == ""
assert credits.readme_sentence(["a"]) == "Merged contributors so far: @a."
assert credits.readme_sentence(["a", "b", "c"]) == "Merged contributors so far: @a, @b and @c."
doc = "x\n<!-- contributors:start -->\nold\n<!-- contributors:end -->\ny"
once = credits.replace_block(doc, "new")
assert once == "x\n<!-- contributors:start -->\nnew\n<!-- contributors:end -->\ny", once
assert credits.replace_block(once, "new") == once
print("contributor_credits: ok")
