#!/usr/bin/env python3
"""Proves `Scripts/homebrew_cask.py` rewrites only the release a cask names. Needs no build."""

import unittest

from homebrew_cask import updated

OLD = "a" * 64
NEW = "b" * 64
CASK = f'''cask "uttrflow" do
  version "26.1.0"
  sha256 "{OLD}"

  url "https://github.com/uttrflow/releases/releases/download/v#{{version}}/Uttrflow.dmg"
  name "Uttrflow"

  app "Uttrflow.app"

  caveats <<~EOS
    Clear the flag once:

      xattr -dr com.apple.quarantine "#{{appdir}}/Uttrflow.app"
  EOS
end
'''


class HomebrewCaskTests(unittest.TestCase):
    def test_changes_only_the_version_and_digest(self):
        expected = CASK.replace("26.1.0", "26.2.0").replace(OLD, NEW)
        self.assertEqual(updated(CASK, "26.2.0", NEW, notarised=False), expected)

    def test_is_unchanged_by_a_second_run(self):
        once = updated(CASK, "26.2.0", NEW, notarised=False)
        self.assertEqual(updated(once, "26.2.0", NEW, notarised=False), once)

    def test_drops_the_quarantine_caveat_once_notarised(self):
        written = updated(CASK, "26.2.0", NEW, notarised=True)
        self.assertNotIn("caveats", written)
        self.assertTrue(written.endswith('  app "Uttrflow.app"\nend\n'))
        self.assertEqual(updated(written, "26.2.0", NEW, notarised=True), written)

    def test_refuses_what_it_cannot_place(self):
        for cask, version, digest in (
            (CASK, "26.2.0-rc.1", NEW),
            (CASK, "26.2.0", "not-a-digest"),
            (CASK.replace('  version "26.1.0"\n', ""), "26.2.0", NEW),
            (CASK + f'  sha256 "{OLD}"\n', "26.2.0", NEW),
            (CASK.replace("v#{version}", "v26.1.0"), "26.2.0", NEW),
        ):
            with self.subTest(version=version, digest=digest), self.assertRaises(ValueError):
                updated(cask, version, digest, notarised=False)


if __name__ == "__main__":
    unittest.main()
