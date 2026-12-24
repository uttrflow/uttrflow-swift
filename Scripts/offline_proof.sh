#!/usr/bin/env bash
#
# Dynamic proof that dictation makes no network connection.
#
# Runs `uttrflow-dev transcribe` on a locally synthesised clip inside a macOS sandbox that
# SIGKILLs the process on its first network syscall. A run that exits 0 made none: a plain
# deny returns an error the program could swallow, a kill cannot be swallowed.
# A control run of curl under the same profile must die (exit 137), or the sandbox is not
# doing its job and the result means nothing.
#
# Needs the speech model on disk (`uttrflow-dev models install`, once, with a network).
# Usage: ./Scripts/offline_proof.sh [--no-build]
set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

[[ "${1:-}" == "--no-build" ]] || xcrun swift build --product uttrflow-dev >/dev/null
BIN="$(xcrun swift build --show-bin-path)/uttrflow-dev"
[[ -x "$BIN" ]] || { echo "offline proof: $BIN missing; build first" >&2; exit 2; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
printf '(version 1)\n(allow default)\n(deny network* (with send-signal SIGKILL))\n' >"$work/kill-on-net.sb"

set +e
sandbox-exec -f "$work/kill-on-net.sb" /usr/bin/curl -s -m 8 -o /dev/null https://1.1.1.1
control=$?
set -e
if [[ $control -ne 137 ]]; then
    echo "offline proof: FAILED, control curl exited $control, not 137; the sandbox is not blocking the network" >&2
    exit 1
fi
echo "  ✓ control: curl killed by the sandbox (exit 137)"

say -o "$work/clip.aiff" "So the offline proof is working. No network at all."
set +e
sandbox-exec -f "$work/kill-on-net.sb" "$BIN" transcribe "$work/clip.aiff"
status=$?
set -e
case $status in
0) echo "  ✓ dictation pipeline ran to completion with zero network syscalls (exit 0)" ;;
137) echo "offline proof: FAILED, dictation tried to use the network (killed, exit 137). Report privately per SECURITY.md; do not open a public issue." >&2; exit 1 ;;
*) echo "offline proof: INCONCLUSIVE, exit $status without a network kill; is the speech model installed (uttrflow-dev models install)?" >&2; exit 1 ;;
esac
