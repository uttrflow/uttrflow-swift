#!/usr/bin/env python3
"""Prove CONTRIBUTING.md keeps its diff-scope section, ahead of the pull request step."""

from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parent.parent
text = (root / "CONTRIBUTING.md").read_text()

heading = "## Keeping the diff to the issue"
assert heading in text, "CONTRIBUTING.md must keep the 'Keeping the diff to the issue' section"
anchor = "(#keeping-the-diff-to-the-issue)"
assert anchor in text, "the how-a-change-gets-in steps must link to that section"
assert text.index("**Keep the diff to the issue") < text.index("**Open a pull request against `main`.**"), (
    "the diff-scope step must come before the open-a-pull-request step")
section = text.split(heading, 1)[1].split("\n## ", 1)[0]
for target in re.findall(r"\]\((Docs/[^)#]+)\)", section):
    assert (root / target).exists(), f"linked page does not exist: {target}"
assert "git diff --stat origin/main" in section, "the section must name the check command"
print("contributing scope self-test: section, ordering and links hold")
