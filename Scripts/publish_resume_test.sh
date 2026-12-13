#!/usr/bin/env bash
# Proves Scripts/publish.sh can resume a publish that failed after the release and its
# two assets were created but before latest.json and appcast.xml were pushed — the gap
# described in the issue this guards. Every network-facing tool (gh, hdiutil, xcrun) is
# faked; only ditto, plutil and git run for real, and all of them stay local.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_root="$(mktemp -d)"
trap 'chmod -R u+w "$test_root" 2>/dev/null; rm -rf "$test_root"' EXIT

# ---------------------------------------------------------------------------
# An isolated copy of the package, so PACKAGE_ROOT inside publish.sh resolves here and
# the real checkout's .build is never touched.
# ---------------------------------------------------------------------------
pkg="$test_root/pkg"
mkdir -p "$pkg/Scripts" "$pkg/.build/artifacts/sparkle/Sparkle/bin"
cp "$repo_root/Scripts/publish.sh" "$pkg/Scripts/publish.sh"
cp "$repo_root/Scripts/appcast.py" "$pkg/Scripts/appcast.py"
cp "$repo_root/Scripts/homebrew_cask.py" "$pkg/Scripts/homebrew_cask.py"
cp "$repo_root/Scripts/update_feed_gate.py" "$pkg/Scripts/update_feed_gate.py"
cp "$repo_root/Scripts/crash_reporting_gate.py" "$pkg/Scripts/crash_reporting_gate.py"
chmod +x "$pkg/Scripts/publish.sh"

cat > "$pkg/.build/artifacts/sparkle/Sparkle/bin/sign_update" <<'EOF'
#!/usr/bin/env bash
# Mimics the two attributes the real tool prints, in the same shape appcast.py parses.
target="${@: -1}"
size="$(stat -f%z "$target" 2>/dev/null || echo 0)"
digest="$(shasum -a 256 "$target" | cut -c1-16)"
echo "sparkle:edSignature=\"fake-$digest==\" length=\"$size\""
EOF
chmod +x "$pkg/.build/artifacts/sparkle/Sparkle/bin/sign_update"

# ---------------------------------------------------------------------------
# A fake .app to mount: a real Info.plist (plutil reads real ones) with no SUFeedURL, so
# the feed gate reports "absent" and asks no key of the fixture.
# ---------------------------------------------------------------------------
app_root="$test_root/app-src/Uttrflow.app"
app_src="$app_root/Contents"
mkdir -p "$app_src"
cat > "$app_src/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleShortVersionString</key>
    <string>2026.9.14</string>
    <key>CFBundleVersion</key>
    <string>42</string>
    <key>UttrflowBuildCommit</key>
    <string>deadbeef</string>
</dict>
</plist>
EOF
printf 'not a real binary, never executed\n' > "$app_src/fixture"
image="$test_root/Uttrflow-test.dmg"
printf 'placeholder disk image bytes\n' > "$image"

# ---------------------------------------------------------------------------
# The downloads repository publish.sh clones, commits to and pushes — a real local git
# repository, so the manifest/appcast half of the script runs unmodified.
# ---------------------------------------------------------------------------
downloads_bare="$test_root/downloads.git"
downloads_seed="$test_root/downloads-seed"
git init -q -b main "$downloads_seed"
git -C "$downloads_seed" config user.email "publish-test@example.invalid"
git -C "$downloads_seed" config user.name "Publish Test"
printf '{}' > "$downloads_seed/latest.json"
printf '<xml/>\n' > "$downloads_seed/appcast.xml"
git -C "$downloads_seed" add latest.json appcast.xml
git -C "$downloads_seed" commit -qm seed
git init -q --bare -b main "$downloads_bare"
git -C "$downloads_seed" remote add origin "$downloads_bare"
git -C "$downloads_seed" push -q origin main

# The Homebrew tap publish.sh updates last, as a real local repository too.
tap_bare="$test_root/tap.git"
tap_seed="$test_root/tap-seed"
git init -q -b main "$tap_seed"
git -C "$tap_seed" config user.email "publish-test@example.invalid"
git -C "$tap_seed" config user.name "Publish Test"
mkdir "$tap_seed/Casks"
cat > "$tap_seed/Casks/uttrflow.rb" <<'EOF'
cask "uttrflow" do
  version "1.0.0"
  sha256 "0000000000000000000000000000000000000000000000000000000000000000"

  url "https://github.com/uttrflow/releases/releases/download/v#{version}/Uttrflow.dmg"
end
EOF
git -C "$tap_seed" add Casks/uttrflow.rb
git -C "$tap_seed" commit -qm seed
git init -q --bare -b main "$tap_bare"
git -C "$tap_seed" remote add origin "$tap_bare"
git -C "$tap_seed" push -q origin main

# ---------------------------------------------------------------------------
# Fakes for every external tool publish.sh shells out to that would otherwise touch the
# network or a real disk image.
# ---------------------------------------------------------------------------
fake_bin="$test_root/bin"
mkdir -p "$fake_bin"
gh_state="$test_root/gh-state"
mkdir -p "$gh_state"

cat > "$fake_bin/hdiutil" <<EOF
#!/usr/bin/env bash
case "\$1" in
    attach)
        mount_dir="\$(mktemp -d /tmp/publish-resume-test-mount.XXXXXX)"
        cp -Rp "$app_root" "\$mount_dir/"
        echo "/dev/disk9s1  \$mount_dir"
        ;;
    detach)
        exit 0
        ;;
    *)
        echo "fake hdiutil: unhandled \$*" >&2
        exit 1
        ;;
esac
EOF
chmod +x "$fake_bin/hdiutil"

cat > "$fake_bin/xcrun" <<'EOF'
#!/usr/bin/env bash
# Every image in this test is treated as unnotarised — the notarised path needs nothing
# different from the resume logic under test.
if [[ "$1" == "stapler" && "$2" == "validate" ]]; then
    exit 1
fi
echo "fake xcrun: unhandled $*" >&2
exit 1
EOF
chmod +x "$fake_bin/xcrun"

cat > "$fake_bin/gh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
state="$gh_state"
downloads="$downloads_bare"

[[ "\$1" != "release" ]] || printf '%s\n' "\$2" >> "\$state/release-calls"

case "\$1 \$2" in
    "auth status")
        exit 0
        ;;
    "release view")
        tag="\$3"
        [[ -f "\$state/created-\$tag" ]] || exit 1
        if [[ "\$*" == *"--json assets"* ]]; then
            cat "\$state/assets-\$tag"
        fi
        exit 0
        ;;
    "release create")
        shift 2
        tag="\$1"; shift
        files=()
        while [[ \$# -gt 0 ]]; do
            case "\$1" in
                --repo|--title|--notes) shift 2 ;;
                --prerelease) shift ;;
                *) files+=("\$1"); shift ;;
            esac
        done
        : > "\$state/assets-\$tag"
        for f in "\${files[@]}"; do
            printf '%s %s\n' "\$(basename "\$f")" "\$(stat -f%z "\$f")" >> "\$state/assets-\$tag"
            mkdir -p "\$state/files-\$tag"
            cp "\$f" "\$state/files-\$tag/"
        done
        touch "\$state/created-\$tag"
        count_file="\$state/create-calls"
        current="0"
        [[ -f "\$count_file" ]] && current="\$(cat "\$count_file")"
        echo "\$((current + 1))" > "\$count_file"
        exit 0
        ;;
    "release download")
        shift 2
        tag="\$1"; shift
        dir=""; patterns=()
        while [[ \$# -gt 0 ]]; do
            case "\$1" in
                --dir) dir="\$2"; shift 2 ;;
                --pattern) patterns+=("\$2"); shift 2 ;;
                --repo) shift 2 ;;
                *) shift ;;
            esac
        done
        for p in "\${patterns[@]}"; do
            cp "\$state/files-\$tag/\$p" "\$dir/" 2>/dev/null || true
        done
        ;;
    "repo clone")
        dest="\$4"
        [[ "\$3" == "test/tap" ]] && downloads="$tap_bare"
        git clone --quiet --depth 1 "\$downloads" "\$dest"
        ;;
    "api user")
        echo "no-reply@example.invalid"
        ;;
    *)
        echo "fake gh: unhandled \$*" >&2
        exit 1
        ;;
esac
EOF
chmod +x "$fake_bin/gh"

export PATH="$fake_bin:$PATH"
export UTTRFLOW_DOWNLOADS_REPO="test/releases"
export UTTRFLOW_TAP_REPO="test/tap"
export SENTRY_DSN="synthetic-environment-dsn"

for dsn in absent empty space tab newline mixed; do
    python3 - "$app_src/Info.plist" "$dsn" <<'PY'
import plistlib
import sys
from pathlib import Path

path = Path(sys.argv[1])
with path.open("rb") as source:
    values = plistlib.load(source)
values.pop("SentryDSN", None)
blank = {"empty": "", "space": " ", "tab": "\t", "newline": "\n", "mixed": " \t\n "}
if sys.argv[2] in blank:
    values["SentryDSN"] = blank[sys.argv[2]]
with path.open("wb") as destination:
    plistlib.dump(values, destination)
PY
    dsn_log="$test_root/dsn-$dsn.log"
    if "$pkg/Scripts/publish.sh" "$image" > "$dsn_log" 2>&1; then
        echo "error: publication accepted a $dsn DSN" >&2
        exit 1
    fi
    grep -Fq 'the image needs a nonblank SentryDSN' "$dsn_log" \
        || { echo "error: $dsn DSN did not stop publication at its artifact gate" >&2; exit 1; }
    [[ ! -f "$gh_state/release-calls" ]] \
        || { echo "error: a rejected DSN mutated the release" >&2; exit 1; }
done
/usr/libexec/PlistBuddy -c 'Set :SentryDSN synthetic-dsn-marker' "$app_src/Info.plist"
printf 'publication rejects six blank artifact DSN forms before release creation\n'

run_log_1="$test_root/run1.log"
run_log_2="$test_root/run2.log"

# ---------------------------------------------------------------------------
# Run 1: release and both assets are created, then the feed push fails — modelled here
# as the downloads remote having gone temporarily unwritable, same as a transient
# GitHub or network failure would leave it.
# ---------------------------------------------------------------------------
chmod -R a-w "$downloads_bare"
if "$pkg/Scripts/publish.sh" "$image" > "$run_log_1" 2>&1; then
    echo "error: first publish run was expected to fail before the feed push" >&2
    cat "$run_log_1" >&2
    exit 1
fi
if ! grep -Fq 'could not push latest.json' "$run_log_1"; then
    echo "error: first run did not fail at the feed push as expected" >&2
    cat "$run_log_1" >&2
    exit 1
fi
chmod -R u+w "$downloads_bare"

if [[ "$(cat "$gh_state/create-calls")" != "1" ]]; then
    echo "error: release create was not called exactly once after the first run" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Run 1b: an image of the same size but different bytes must be refused, not resumed.
# ---------------------------------------------------------------------------
cp "$image" "$test_root/image.orig"
printf 'PLACEHOLDER disk image bytes\n' > "$image"
run_log_drift="$test_root/run-drift.log"
if "$pkg/Scripts/publish.sh" "$image" > "$run_log_drift" 2>&1; then
    echo "error: a same-size, different-content image was resumed" >&2
    cat "$run_log_drift" >&2
    exit 1
fi
if ! grep -Fq 'with different assets' "$run_log_drift"; then
    echo "error: the drifted image did not fail on the content check" >&2
    cat "$run_log_drift" >&2
    exit 1
fi
cp "$test_root/image.orig" "$image"

# ---------------------------------------------------------------------------
# Run 1c: the feed push works and the tap push fails, which must say Homebrew is behind.
# ---------------------------------------------------------------------------
chmod -R a-w "$tap_bare"
run_log_tap="$test_root/run-tap.log"
if "$pkg/Scripts/publish.sh" "$image" > "$run_log_tap" 2>&1; then
    echo "error: a failed tap push was reported as a finished publish" >&2
    cat "$run_log_tap" >&2
    exit 1
fi
if ! grep -Fq 'Homebrew still installs the previous version' "$run_log_tap"; then
    echo "error: the failed tap push did not say Homebrew is behind" >&2
    cat "$run_log_tap" >&2
    exit 1
fi
chmod -R u+w "$tap_bare"

# The archive is rebuilt with the same size and different bytes, as a re-signed build would be.
printf 'NOT a real binary, never executed\n' > "$app_src/fixture"

# ---------------------------------------------------------------------------
# Run 2: the same command, unchanged inputs. It must resume — reuse the already-created
# release rather than fail on the existing tag, and finish the feed update.
# ---------------------------------------------------------------------------
if ! "$pkg/Scripts/publish.sh" "$image" > "$run_log_2" 2>&1; then
    echo "error: the rerun did not finish" >&2
    cat "$run_log_2" >&2
    exit 1
fi
if ! grep -Fq 'resuming the feed update' "$run_log_2"; then
    echo "error: the rerun did not take the resume path" >&2
    cat "$run_log_2" >&2
    exit 1
fi
if [[ "$(cat "$gh_state/create-calls")" != "1" ]]; then
    echo "error: the rerun created a second release instead of resuming" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# The feed itself must carry the resumed run's version — proof the manifest and appcast
# actually reached the downloads repository, not just that the script exited 0.
# ---------------------------------------------------------------------------
verify_clone="$test_root/verify-clone"
git clone --quiet "$downloads_bare" "$verify_clone"
if ! grep -Fq '2026.9.14' "$verify_clone/latest.json"; then
    echo "error: latest.json was not updated to the published version" >&2
    cat "$verify_clone/latest.json" >&2
    exit 1
fi
if ! grep -Fq '2026.9.14' "$verify_clone/appcast.xml"; then
    echo "error: appcast.xml was not updated to the published version" >&2
    cat "$verify_clone/appcast.xml" >&2
    exit 1
fi

published_signature="fake-$(shasum -a 256 "$gh_state/files-v2026.9.14/Uttrflow.zip" | cut -c1-16)=="
if ! grep -Fq "$published_signature" "$verify_clone/appcast.xml"; then
    echo "error: the appcast signature is not the signature of the published archive" >&2
    cat "$verify_clone/appcast.xml" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# The tap must name the resumed version and the uploaded image, under the no-reply address.
# ---------------------------------------------------------------------------
tap_clone="$test_root/tap-clone"
git clone --quiet "$tap_bare" "$tap_clone"
published_digest="$(shasum -a 256 "$gh_state/files-v2026.9.14/Uttrflow.dmg" | cut -d' ' -f1)"
if ! grep -Fq 'version "2026.9.14"' "$tap_clone/Casks/uttrflow.rb" \
    || ! grep -Fq "sha256 \"$published_digest\"" "$tap_clone/Casks/uttrflow.rb"; then
    echo "error: the cask does not name the published version and image" >&2
    cat "$tap_clone/Casks/uttrflow.rb" >&2
    exit 1
fi
if [[ "$(git -C "$tap_clone" log -1 --format=%ae)" != "no-reply@example.invalid" ]]; then
    echo "error: the tap commit does not use the account's no-reply address" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# A release candidate, and a publish to another repository, both leave the tap alone.
# ---------------------------------------------------------------------------
tap_head="$(git -C "$tap_bare" rev-parse main)"
run_log_rc="$test_root/run-rc.log"
GITHUB_REF_NAME="v2026.9.14-rc.1" "$pkg/Scripts/publish.sh" "$image" > "$run_log_rc" 2>&1 \
    || { echo "error: the release candidate did not publish" >&2; cat "$run_log_rc" >&2; exit 1; }
run_log_elsewhere="$test_root/run-elsewhere.log"
env -u UTTRFLOW_TAP_REPO "$pkg/Scripts/publish.sh" "$image" > "$run_log_elsewhere" 2>&1 \
    || { echo "error: the publish without a tap did not finish" >&2; cat "$run_log_elsewhere" >&2; exit 1; }
if grep -Fq 'Pointing the Homebrew cask' "$run_log_rc" "$run_log_elsewhere" \
    || [[ "$(git -C "$tap_bare" rev-parse main)" != "$tap_head" ]]; then
    echo "error: a release candidate or another repository's publish moved the tap" >&2
    exit 1
fi

printf 'publish resume test passed\n'
if grep -Fq 'synthetic-dsn-marker' "$run_log_1" "$run_log_2"; then
    echo "error: publication disclosed the DSN" >&2
    exit 1
fi
