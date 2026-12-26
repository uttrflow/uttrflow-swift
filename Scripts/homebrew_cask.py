#!/usr/bin/env python3
"""Points a Homebrew cask at a published release. Called by `Scripts/publish.sh`; see `Docs/releasing.md`."""

import argparse
import pathlib
import re
import sys

VERSION_LINE = re.compile(r'^  version "[^"\n]*"$', re.MULTILINE)
DIGEST_LINE = re.compile(r'^  sha256 "[^"\n]*"$', re.MULTILINE)
QUARANTINE_CAVEAT = re.compile(r"\n  caveats <<~EOS\n(?:(?!  EOS\n).*\n)*  EOS\n")


def updated(cask: str, version: str, digest: str, notarised: bool) -> str:
    """The cask naming `version` and `digest`, without its quarantine caveat once the build is notarised."""
    if not re.fullmatch(r"\d+(\.\d+)+", version):
        raise ValueError(f"'{version}' is not a release version")
    if not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise ValueError(f"'{digest}' is not a SHA-256 digest")
    if "/download/v#{version}/Uttrflow.dmg" not in cask:
        raise ValueError("the cask's url does not follow its version")
    for pattern, line in ((VERSION_LINE, f'  version "{version}"'), (DIGEST_LINE, f'  sha256 "{digest}"')):
        cask, count = pattern.subn(line, cask)
        if count != 1:
            raise ValueError(f"expected one line like '{line.strip()}' in the cask, found {count}")
    return QUARANTINE_CAVEAT.sub("", cask) if notarised else cask


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cask", type=pathlib.Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--notarised", action="store_true")
    arguments = parser.parse_args()
    try:
        text = updated(
            arguments.cask.read_text(), arguments.version, arguments.sha256, arguments.notarised)
    except (OSError, ValueError) as problem:
        print(f"homebrew_cask.py: {problem}", file=sys.stderr)
        return 1
    arguments.cask.write_text(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
