#!/usr/bin/env bash
# First-run setup for a fresh clone: check the machine, install the git hooks, build once.
# It does not run `make verify`; that is the pre-push step.
set -euo pipefail

fail() { echo "bootstrap: $1" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "Uttrflow builds on macOS only."
[ "$(uname -m)" = "arm64" ] || fail "an Apple Silicon Mac is required (this one reports $(uname -m))."

macos_major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$macos_major" -ge 26 ] || fail "macOS 26 or later is required (this is $(sw_vers -productVersion))."

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
[ -d "$DEVELOPER_DIR" ] || fail "no Xcode at $DEVELOPER_DIR. Install Xcode 26.6 or later, or set DEVELOPER_DIR to it."

xcode_version="$(xcodebuild -version 2>/dev/null | awk '/^Xcode/ {print $2; exit}')"
[ -n "$xcode_version" ] || fail "could not read the Xcode version from $DEVELOPER_DIR."
required="26.6"
lowest="$(printf '%s\n%s\n' "$required" "$xcode_version" | sort -V | head -n 1)"
[ "$lowest" = "$required" ] || fail "Xcode $required or later is required (found $xcode_version)."

# A full disk fails deep inside codesign or SwiftPM with an opaque error; say so up front.
min_free_gb=8
free_gb="$(df -g . | awk 'NR==2 {print $4}')"
[ "${free_gb:-0}" -ge "$min_free_gb" ] || fail "only ${free_gb:-0} GB free here; a first build needs about $min_free_gb GB. Free some space and run again."

echo "macOS $(sw_vers -productVersion), arm64, Xcode $xcode_version: ok"

make hooks
echo "Building the app and the test targets once; a cold clone takes about 10 minutes..."
xcrun swift build --build-tests

cat <<'NEXT'

Ready. Next:
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  swift test --filter <TestCase>     # the fast loop, one test case
  make verify                        # the full gate, before you push
NEXT
