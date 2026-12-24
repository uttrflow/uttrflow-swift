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
        return gen.build(numbers, previous or {}, {"optedout"}, {"maintainer-example"}, recorder or Recorder())

    def test_numbers_carry_their_version(self):
        numbers = gen.changelog_numbers(CHANGELOG)
        self.assertEqual(numbers[101], "Unreleased")
        self.assertEqual(numbers[107], "26.1201.0")
        self.assertNotIn("example", str(numbers))

    def test_merged_authors_only(self):
        document = self.build()
        logins = [person["login"] for person in document["contributors"]]
        self.assertEqual(logins, ["alice-example", "maintainer-example", "carol-example"])
        self.assertEqual(document["notMergedPullRequests"], [102, 103, 106, 999])

    def test_prs_newest_first_with_name_and_links(self):
        alice = self.build()["contributors"][0]
        self.assertEqual([pr["number"] for pr in alice["prs"]], [107, 101])
        self.assertEqual(alice["name"], "Alice Example")
        self.assertTrue(alice["profileUrl"].startswith("https://github.com/"))

    def test_maintainers_are_marked(self):
        flags = {p["login"]: p["maintainer"] for p in self.build()["contributors"]}
        self.assertEqual(flags, {"alice-example": False, "maintainer-example": True, "carol-example": False})

    def test_idempotent_and_cached(self):
        first = self.build()
        recorder = Recorder()
        second = self.build(previous=json.loads(gen.render(first)), recorder=recorder)
        self.assertEqual(gen.render(first), gen.render(second))
        # Only the opted-out PR is asked again: remembering it would write the login into the file.
        self.assertEqual(recorder.calls, ["/repos/uttrflow/uttrflow-swift/pulls/105"])


if __name__ == "__main__":
    unittest.main()
