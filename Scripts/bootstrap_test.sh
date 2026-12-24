#!/usr/bin/env bash
# Proves bootstrap.sh refuses a toolchain that is too old, and says why.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$repo_root/Scripts/bootstrap.sh"

run() {
    env BOOTSTRAP_CHECK_ONLY=1 BOOTSTRAP_ARCH=arm64 BOOTSTRAP_MACOS_VERSION=26.5.1 BOOTSTRAP_XCODE_VERSION=26.6 "$@" "$script" 2>&1
}

expect_fail() {
    local needle="$1"
    shift
    local out
    if out="$(run "$@")"; then
        printf 'error: expected bootstrap to refuse (%s), it passed\n' "$needle" >&2
        return 1
    fi
    [[ "$out" == *"$needle"* ]] || { printf 'error: refusal lacked "%s": %s\n' "$needle" "$out" >&2; return 1; }
}

run >/dev/null
run BOOTSTRAP_XCODE_VERSION=26.10 >/dev/null
expect_fail "Xcode 26.6 or later" BOOTSTRAP_XCODE_VERSION=26.5
expect_fail "macOS 26 or later" BOOTSTRAP_MACOS_VERSION=15.6
expect_fail "Apple Silicon" BOOTSTRAP_ARCH=x86_64
expect_fail "No Xcode at" DEVELOPER_DIR=/nonexistent
echo "bootstrap checks: ok"
