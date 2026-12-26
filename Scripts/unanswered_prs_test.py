#!/usr/bin/env python3
"""Proves unanswered_prs lists only outside pull requests a maintainer has left waiting."""
import contextlib
import datetime as dt
import io
import json
import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import unanswered_prs as prs  # noqa: E402

NOW = dt.datetime(2026, 12, 25, 12, tzinfo=dt.timezone.utc)
OWNERS = prs.code_owners("# reviewed by @not-an-owner\n*   @Maintainer-x @org/team  # @nor-this\n")
assert OWNERS == {"maintainer-x", "org/team"}, OWNERS


def pull(number, login="outsider", association="CONTRIBUTOR", created="2026-12-20T12:00:00Z", **extra):
    return {
        "number": number, "title": "Fix a typo", "html_url": f"https://example.com/pull/{number}",
        "user": {"login": login, "type": "User"}, "author_association": association,
        "created_at": created, "draft": False, "pushed_at": created, "replies": [], **extra,
    }


def reply(at, login="maintainer-x", association="CONTRIBUTOR", kind="User"):
    return {"user": {"login": login, "type": kind}, "author_association": association, "created_at": at}


def listed(*pulls, hours=48):
    return [p["number"] for p, _ in prs.unanswered(list(pulls), OWNERS, hours, NOW)]


assert listed(pull(1), pull(2, created="2026-12-10T12:00:00Z")) == [2, 1]
assert listed(pull(1, created="2026-12-23T12:00:00Z")) == [1]
assert listed(pull(1, created="2026-12-23T12:00:01Z")) == []
assert listed(pull(1, created="2026-12-25T11:00:00Z"), hours=0) == [1]

assert listed(pull(1, association="OWNER"), pull(2, association="MEMBER")) == []
assert listed(pull(1, association="COLLABORATOR"), pull(2, login="Maintainer-X")) == []
assert listed(pull(1, draft=True), pull(2, user={"login": "app[bot]", "type": "Bot"})) == []
assert listed(pull(1, user=None)) == [1]

for association in ("OWNER", "MEMBER", "COLLABORATOR"):
    assert listed(pull(1, replies=[reply("2026-12-21T12:00:00Z", "someone", association)])) == []
assert listed(pull(1, replies=[reply("2026-12-21T12:00:00Z")])) == []
assert listed(pull(1, replies=[reply("2026-12-21T12:00:00Z", "outsider")])) == [1]
assert listed(pull(1, replies=[reply("2026-12-21T12:00:00Z", "app[bot]", "MEMBER", "Bot")])) == [1]

pushed = {"pushed_at": "2026-12-22T12:00:00Z"}
assert listed(pull(1, **pushed, replies=[reply("2026-12-21T12:00:00Z")])) == [1]
assert listed(pull(1, **pushed, replies=[reply("2026-12-23T12:00:00Z")])) == []
assert listed(pull(1, pushed_at="2026-12-24T12:00:00Z")) == []
assert listed(pull(1, created="2026-12-24T12:00:00Z", pushed_at="2026-12-01T12:00:00Z")) == []
assert listed(pull(1, pushed_at="2027-06-01T12:00:00Z")) == [1]

table = prs.render(prs.unanswered([pull(7, title="A | b\n[x](y) <b>")], OWNERS, 48, NOW), 48)
assert table.splitlines()[-1] == (
    r"| 5 days 0 hours | [#7](https://example.com/pull/7) A \| b \[x\]\(y\) \<b\> | outsider |"
), table
assert prs.render([], 48) == (
    "## Outside pull requests waiting for a maintainer\n\n"
    "No open pull request has waited 48 hours or more."
)


def ago(hours):
    return f"{dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=hours):%Y-%m-%dT%H:%M:%SZ}"


def api_pull(number, hours):
    return {**pull(number, created=ago(hours)), "head": {"sha": f"sha{number}"}}


def review(at):
    return {"user": {"login": "someone", "type": "User"}, "author_association": "MEMBER", "submitted_at": at}


REPLIES = {
    "issues/2/comments": [reply(ago(90), "someone", "MEMBER")],
    "pulls/3/reviews": [review(ago(90))],
    "pulls/4/reviews": [review(None)],
}


def fake_run(*command):
    path = command[-1].removeprefix("repos/owner/name/")
    if path.startswith("commits/"):
        old, new = ago(300), ago(1)
        return json.dumps({"commit": {"committer": {"date": old}, "author": {"date": new}}})
    assert command[:4] == ("gh", "api", "--paginate", "--slurp"), command
    if path.startswith("pulls?state=open&"):
        return json.dumps([[api_pull(1, 100), api_pull(2, 100)], [api_pull(3, 100), api_pull(4, 200), api_pull(5, 40)]])
    return json.dumps([[], REPLIES.get(path.split("?")[0], [])])


def summary(*arguments):
    output = io.StringIO()
    sys.argv = ["unanswered_prs.py", "--repo", "owner/name", *arguments]
    with contextlib.redirect_stdout(output):
        assert prs.main() == 0
    return [int(number) for number in re.findall(r"\[#(\d+)\]", output.getvalue())]


prs.run = fake_run
assert summary() == [4, 1], summary()
assert summary("--hours", "0") == [4, 1, 5]
print("unanswered_prs: ok")
