#!/usr/bin/env bash
# Proves the home-directory path check in pii_audit.sh fails on a real account name and
# passes on the placeholder. Scans a scratch directory outside the tree, so it cannot disturb a parallel audit.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

scratch_dir="$(mktemp -d)"
scratch="$scratch_dir/sample.txt"
trap 'rm -rf "$scratch_dir"' EXIT

run_audit() { PII_AUDIT_PATH_DIR="$scratch_dir" ./Scripts/pii_audit.sh >/dev/null 2>&1; }

printf 'sample: /Users/%s/Documents\n' "jsmith" >"$scratch"
if run_audit; then
    echo "error: pii_audit.sh accepted a real account name in a /Users/ path" >&2
    exit 1
fi

printf 'sample: /Users/you/Documents\n' >"$scratch"
if ! run_audit; then
    echo "error: pii_audit.sh rejected the /Users/you/ placeholder" >&2
    exit 1
fi

echo "pii audit test passed: a real account name fails, /Users/you/ passes"
