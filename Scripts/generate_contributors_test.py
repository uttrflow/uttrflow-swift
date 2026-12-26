#!/usr/bin/env python3
"""Proves generate-contributors.py: merged authors only, bots and exclusions dropped, reruns identical."""

import importlib.util
import json
import pathlib
import unittest

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("generate_contributors", HERE / "generate-contributors.py")
gen = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gen)

FIXTURE = json.loads((HERE / "fixtures" / "contributors_api.json").read_text(encoding="utf-8"))
CHANGELOG = """# Changelog

## [Unreleased]
- Fix one (#101, #102).
- A bug report (#999).

## [26.1201.0] — 2026-12-01
- Bot bump (#103), maintainer fix (#104), opted out (#105), unmerged (#106), second fix (#107), late fix (#108).

[Unreleased]: https://example.com/compare
"""


class Recorder:
    def __init__(self):
        self.calls = []

    def __call__(self, path):
        self.calls.append(path)
        return FIXTURE.get(path)


class GenerateContributorsTest(unittest.TestCase):
    def build(self, previous=None, recorder=None):
        numbers = gen.changelog_numbers(CHANGELOG)
        return gen.build(numbers, previous or {}, {"optedout"}, recorder or Recorder())

    def test_numbers_carry_their_version(self):
        numbers = gen.changelog_numbers(CHANGELOG)
        self.assertEqual(numbers[101], "Unreleased")
        self.assertEqual(numbers[107], "26.1201.0")
        self.assertNotIn("example", str(numbers))

    def test_references_before_first_heading_are_unreleased(self):
        self.assertEqual(gen.changelog_numbers("Intro (#321).\n\n## [1.0] - x\n- Fix (#322).\n"),
                         {321: "Unreleased", 322: "1.0"})
        self.assertEqual(gen.changelog_numbers("No headings (#323)."), {323: "Unreleased"})

    def test_cached_pr_takes_the_current_version(self):
        first = self.build()
        alice = next(p for p in first["contributors"] if p["login"] == "alice-example")
        self.assertEqual(next(pr for pr in alice["prs"] if pr["number"] == 101)["version"], "Unreleased")
        numbers = gen.changelog_numbers(CHANGELOG)
        numbers[101] = "26.1202.0"
        second = gen.build(numbers, first, {"optedout"}, Recorder())
        alice = next(p for p in second["contributors"] if p["login"] == "alice-example")
        self.assertEqual(next(pr for pr in alice["prs"] if pr["number"] == 101)["version"], "26.1202.0")

    def test_unmerged_pull_request_is_asked_about_again(self):
        recorder = Recorder()
        first = self.build(recorder=recorder)
        self.assertNotIn(106, first["skippedPullRequests"])
        again = Recorder()
        self.build(previous=first, recorder=again)
        self.assertIn("/repos/uttrflow/uttrflow-swift/pulls/106", again.calls)

    def test_merged_authors_only(self):
        document = self.build()
        logins = [person["login"] for person in document["contributors"]]
        self.assertEqual(logins, ["alice-example", "carol-example"])
        self.assertEqual(document["skippedPullRequests"], [103, 104, 999])

    def test_prs_newest_first_with_links(self):
        alice = self.build()["contributors"][0]
        self.assertEqual([pr["number"] for pr in alice["prs"]], [107, 101])
        self.assertNotIn("name", alice)
        self.assertTrue(alice["profileUrl"].startswith("https://github.com/"))

    def test_owner_and_members_are_not_credited(self):
        document = self.build()
        self.assertNotIn("maintainer-example", [p["login"] for p in document["contributors"]])
        self.assertEqual(gen.credits.INSIDERS, {"OWNER", "MEMBER", "COLLABORATOR"})
        self.assertNotIn("maintainer", json.dumps(document))

    def test_idempotent_and_cached(self):
        first = self.build()
        recorder = Recorder()
        second = self.build(previous=json.loads(gen.render(first)), recorder=recorder)
        self.assertEqual(gen.render(first), gen.render(second))
        # Asked again: the opted-out PR (remembering it would write the login into the file) and
        # the two unmerged ones (they may be reopened and merged).
        base = "/repos/uttrflow/uttrflow-swift/pulls/"
        self.assertEqual(recorder.calls, [base + "102", base + "105", base + "106"])

    def people(self, count):
        return {"contributors": [
            {"login": f"user-{i}", "profileUrl": f"https://github.com/user-{i}",
             "avatarUrl": f"https://avatars.githubusercontent.com/u/{i}?v=4"} for i in range(count)]}

    def test_readme_block_lists_every_login_newest_first(self):
        block = gen.readme_block(self.people(3))
        self.assertIn("3 people have shipped changes", block)
        self.assertLess(block.index('alt="user-2"'), block.index('alt="user-0"'))
        self.assertIn("All 3 names", block)
        self.assertIn("[user-1](https://github.com/user-1)", block)
        self.assertNotIn("@", block)

    def test_readme_block_states(self):
        self.assertNotIn("<img", gen.readme_block(self.people(0)))
        self.assertIn("CONTRIBUTING.md", gen.readme_block(self.people(0)))
        self.assertIn("1 person has", gen.readme_block(self.people(1)))
        big = gen.readme_block(self.people(301))
        self.assertEqual(big.count("<img"), gen.AVATAR_LIMIT)
        self.assertIn("[user-0](", big)

    def test_readme_update_replaces_only_the_block_and_is_idempotent(self):
        text = "top\n<!-- contributors:start -->\nold\n<!-- contributors:end -->\nbottom\n"
        once = gen.update_readme(text, self.people(2))
        self.assertTrue(once.startswith("top\n<!-- contributors:start -->\n## Contributors"))
        self.assertTrue(once.endswith("<!-- contributors:end -->\nbottom\n"))
        self.assertEqual(once, gen.update_readme(once, self.people(2)))
        with self.assertRaises(SystemExit):
            gen.update_readme("no markers", self.people(2))


if __name__ == "__main__":
    unittest.main()
