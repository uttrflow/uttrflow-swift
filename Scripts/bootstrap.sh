#!/usr/bin/env bash
# Sets up a fresh clone: checks the toolchain, resolves packages, installs the git hooks.
set -euo pipefail

min_macos_major=26
min_xcode="26.6"
developer_dir="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export DEVELOPER_DIR="$developer_dir"

fail() {
    printf 'error: %s\n' "$1" >&2
    exit 1
}

version_at_least() {
    [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" == "$2" ]]
}

arch="${BOOTSTRAP_ARCH:-$(uname -m)}"
[[ "$arch" == "arm64" ]] || fail "Uttrflow needs an Apple Silicon Mac; this one reports '$arch'."

macos="${BOOTSTRAP_MACOS_VERSION:-$(sw_vers -productVersion)}"
(( ${macos%%.*} >= min_macos_major )) \
    || fail "macOS $min_macos_major or later is required; this Mac runs $macos. Update macOS, then run 'make bootstrap' again."

[[ -d "$developer_dir" ]] \
    || fail "No Xcode at $developer_dir. Install Xcode $min_xcode or later, or set DEVELOPER_DIR to its Contents/Developer folder."

if [[ -n "${BOOTSTRAP_XCODE_VERSION:-}" ]]; then
    xcode="$BOOTSTRAP_XCODE_VERSION"
else
    xcode="$(xcodebuild -version 2>/dev/null | sed -n 's/^Xcode //p' | head -n 1)"
fi
[[ -n "$xcode" ]] || fail "Could not read the Xcode version from $developer_dir. Open Xcode once to accept its licence, then run 'make bootstrap' again."
version_at_least "$xcode" "$min_xcode" \
    || fail "Xcode $min_xcode or later is required; $developer_dir is Xcode $xcode."

printf 'macOS %s, Xcode %s, %s: ok\n' "$macos" "$xcode" "$arch"

if [[ "${BOOTSTRAP_CHECK_ONLY:-}" == "1" ]]; then
    exit 0
fi

echo "Resolving Swift packages..."
xcrun swift package resolve
make hooks

cat <<'NEXT'

Ready. Next:
  swift test --filter UttrflowCoreTests    # the fast loop: one test target
  make app && open dist/Uttrflow.app       # build and run the app
Before every push: make verify
NEXT
