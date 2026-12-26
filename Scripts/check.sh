#!/bin/bash
# The quick loop: lint, build, and the tests of each module your branch changes. `make verify` is still the gate.
set -euo pipefail

base="${CHECK_BASE:-origin/main}"
swift="xcrun swift"

xcrun swift-format lint --strict --recursive --configuration .swift-format Sources Tests UITests

changed=$({ git diff --name-only "$base"...HEAD; git diff --name-only HEAD; git ls-files --others --exclude-standard; } | sort -u)
modules=$(printf '%s\n' "$changed" | sed -n -E 's#^Sources/([^/]+)/.*#\1Tests#p; s#^Tests/([^/]+Tests)/.*#\1#p' | sort -u)

$swift build --build-tests

if [ -z "$modules" ]; then
  echo "check: no module changed against $base, so no tests ran. Run make verify before you push."
  exit 0
fi

filter=$(printf '%s\n' $modules | paste -sd'|' -)
echo "check: testing $(printf '%s ' $modules)"
$swift test --skip-build --filter "^(${filter})\\."
echo "check: passed. make verify is still the gate before you push."
