#!/usr/bin/env bash
#
# Publishes a built disk image to the public downloads repository.
#
#   ./Scripts/publish.sh                       publish the one image in dist/
#   ./Scripts/publish.sh dist/Uttrflow-X.dmg   publish that one
#   ./Scripts/publish.sh --dry-run             say exactly what would happen, change nothing
#
# This was a GitHub Actions workflow for about an hour. It is a script because the
# workflow could not run: macOS runners bill at ten times Linux, this project's included
# minutes went in two days, and jobs stopped starting. Rather than pay for a runner to do
# what this Mac was going to do anyway, it happens here.
#
# Which turns out to be simpler rather than merely cheaper. A runner needs the Developer
# ID certificate uploaded as a base64 secret, its password as a second secret, an Apple
# app-specific password as a third, and a personal access token as a fourth — because
# GITHUB_TOKEN cannot write to another repository. All four already exist on the machine
# that built the image: the certificate is in the keychain, the notary credentials are in
# a keychain profile, and `gh` is logged in. Nothing has to be copied anywhere to be used.
#
# What this does NOT do is build or notarise. `make release` does that, and this refuses
# to publish anything it has not been able to check. The division is deliberate: building
# is slow and repeatable, publishing is fast and public.
set -euo pipefail

PACKAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PACKAGE_ROOT"

DOWNLOADS_REPO="${UTTRFLOW_DOWNLOADS_REPO:-uttrflow/releases}"
# The cask names uttrflow/releases, so a publish to any other repository leaves the tap alone unless told otherwise.
TAP_REPO="${UTTRFLOW_TAP_REPO:-}"
[[ -n "$TAP_REPO" || "$DOWNLOADS_REPO" != "uttrflow/releases" ]] || TAP_REPO="uttrflow/homebrew-tap"
# No version in the asset name, and that is the whole mechanism behind a permanent
# download link: GitHub resolves /releases/latest/download/<asset> to the newest release
# carrying an asset of exactly that name. A version here would 404 that URL tomorrow.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASSET="Uttrflow.dmg"
# What the updater fetches. Like the image, no version in the name: the appcast carries
# the version, and a constant name keeps the release layout the same every time.
ARCHIVE="Uttrflow.zip"
SIGN_UPDATE=".build/artifacts/sparkle/Sparkle/bin/sign_update"
GENERATE_KEYS=".build/artifacts/sparkle/Sparkle/bin/generate_keys"

DRY_RUN=no
EXPLICIT=""
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=yes ;;
        -*) echo "error: unknown option '$arg'" >&2; exit 1 ;;
        *) EXPLICIT="$arg" ;;
    esac
done

fail() { echo "error: $*" >&2; exit 1; }
step() { printf '\n== %s\n' "$*"; }

command -v gh >/dev/null 2>&1 || fail "the GitHub CLI is not installed"
gh auth status >/dev/null 2>&1 || fail "gh is not logged in — run: gh auth login"

# ---------------------------------------------------------------------------
# What is being published
# ---------------------------------------------------------------------------

step "Reading the image"

# Never "the first one". `ls` sorts alphabetically, so with a calendar version in the
# filename an old 0.1.0 image sorts *before* 2026.8.25.19.0 and would be published in its
# place — silently, with the right-looking command and the wrong build. Publishing the
# wrong artefact is not a mistake that announces itself, so ambiguity is refused outright.
if [[ -n "$EXPLICIT" ]]; then
    IMAGE="$EXPLICIT"
    [[ -f "$IMAGE" ]] || fail "no disk image at $IMAGE"
else
    FOUND=()
    while IFS= read -r found; do FOUND+=("$found"); done \
        < <(find dist -maxdepth 1 -name 'Uttrflow-*.dmg' 2>/dev/null | LC_ALL=C sort)

    (( ${#FOUND[@]} > 0 )) || fail "$(
        printf 'no disk image in dist/.\n'
        printf '  Build one first:\n'
        printf '    make release   Developer ID, notarised — the thing users download\n'
        printf '    make app-hardened && make dmg   a test build, no certificate needed'
    )"

    (( ${#FOUND[@]} == 1 )) || fail "$(
        printf 'more than one disk image in dist/, and no way to tell which you meant:\n'
        printf '%s\n' "${FOUND[@]}" | sed 's/^/    /'
        printf '  Name one:      ./Scripts/publish.sh dist/Uttrflow-<version>.dmg\n'
        printf '  Or start over: make clean'
    )"

    IMAGE="${FOUND[0]}"
fi

# Everything about the release is read out of the artefact rather than passed in, so the
# tag, the version and the notes cannot disagree with the file they describe.
MOUNTED=""
# Every release-sized temporary this script stages, so a trap on EXIT clears them all on
# success and on every failure path, dry run included — nothing here is a kept artifact.
ARCHIVE_STAGE=""
STAGE=""
CLONE=""
TAP_CLONE=""
cleanup() {
    [[ -n "$MOUNTED" ]] && hdiutil detach "$MOUNTED" -quiet -force >/dev/null 2>&1 || true
    [[ -n "$ARCHIVE_STAGE" ]] && rm -rf "$ARCHIVE_STAGE" || true
    [[ -n "$STAGE" ]] && rm -rf "$STAGE" || true
    [[ -n "$CLONE" ]] && rm -rf "$CLONE" || true
    [[ -n "$TAP_CLONE" ]] && rm -rf "$TAP_CLONE" || true
}
trap cleanup EXIT

MOUNT_OUTPUT="$(hdiutil attach "$IMAGE" -readonly -noverify -nobrowse -mountrandom /tmp)" \
    || fail "$IMAGE will not mount"
MOUNTED="$(printf '%s\n' "$MOUNT_OUTPUT" | grep -o '/tmp/[^[:space:]]*' | head -1)"
APP="$(find "$MOUNTED" -maxdepth 1 -name '*.app' | head -1)"
[[ -n "$APP" ]] || fail "there is no application inside $IMAGE"

FEED_CHECK="$(python3 "$SCRIPT_DIR/update_feed_gate.py" check-plist "$APP/Contents/Info.plist" --forbid-local 2>&1)" \
    || fail "$FEED_CHECK"

python3 "$SCRIPT_DIR/crash_reporting_gate.py" plist "$APP/Contents/Info.plist" || exit 1

VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$APP/Contents/Info.plist")"
# Sparkle compares CFBundleVersion and displays the short string. An appcast with
# only one of the two either cannot decide what is newer or cannot say what it is.
BUILD="$(plutil -extract CFBundleVersion raw -o - "$APP/Contents/Info.plist")"
# The commit the image was built from, read from the image rather than from the checkout.
# A tag naming the terminal's HEAD says nothing about the artifact beside it.
BUILD_COMMIT="$(plutil -extract UttrflowBuildCommit raw -o - "$APP/Contents/Info.plist" 2>/dev/null || true)"
[[ -n "$BUILD_COMMIT" ]] \
    || fail "$(
        printf 'the image carries no UttrflowBuildCommit, so this release cannot be named\n'
        printf '  after the commit it was built from. Rebuild with Scripts/bundle.sh.'
    )"
[[ "$BUILD_COMMIT" == *-dirty ]] \
    && fail "the image was built from a dirty checkout ($BUILD_COMMIT); commit first"

# Notarised or not is a property of the file, not a matter of intent. Asked of the image,
# because the image is what somebody downloads and what Gatekeeper is shown first.
#
# It decides the TAG and the wording, and deliberately NOT the visibility. Every build
# published here is a full release, so GitHub's /releases/latest/download/ URL resolves to
# the newest one and the download button needs no change when a build is notarised for the
# first time. The unsigned window is a stated cost of that: until a Developer ID exists,
# the address on the site serves a build macOS calls damaged.
if xcrun stapler validate "$IMAGE" >/dev/null 2>&1; then
    NOTARISED=yes
else
    NOTARISED=no
fi

# Sparkle's tools arrive with the package, not with the build: `make app` goes through
# xcodebuild into .build/xcode, which never populates SwiftPM's own artifacts. A fresh
# clone therefore reaches this point with no signing tool at all — resolved here rather
# than left as a precondition nobody knew about.
if [[ ! -x "$SIGN_UPDATE" ]]; then
    printf '  resolving Sparkle for its signing tool\n'
    swift package resolve >/dev/null 2>&1 \
        || fail "could not resolve the package to get $SIGN_UPDATE"
fi
[[ -x "$SIGN_UPDATE" ]] || fail "$(
    printf '%s is missing even after resolving.\n' "$SIGN_UPDATE"
    printf '  Without it the archive cannot be signed, and an unsigned archive is one\n'
    printf '  every installed copy will refuse.'
)"

# The zip the updater fetches, built from the app *inside the image* and before it is
# detached — so the two assets in the release cannot be different builds. Staged here and
# uploaded further down with everything else.
ARCHIVE_STAGE="$(mktemp -d -t uttrflow-archive)"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ARCHIVE_STAGE/$ARCHIVE" \
    || fail "could not build $ARCHIVE"

hdiutil detach "$MOUNTED" -quiet; MOUNTED=""

SIZE="$(stat -f%z "$IMAGE")"
# Computed here, not beside the appcast, so a rerun can compare it against an
# already-uploaded release before deciding whether to resume.
ARCHIVE_SIZE="$(stat -f%z "$ARCHIVE_STAGE/$ARCHIVE")"

# The archive's own signature and length, which is what an appcast enclosure carries.
# Signed with the EdDSA key in this Mac's login keychain — see Docs/releasing.md ("Updating"). An
# installed copy checks the archive against this signature before unpacking it, because the
# app sets SUVerifyUpdateBeforeExtraction; without that setting an ad-hoc build would also
# weigh the code signature, which for an ad-hoc build is not a stable identity.
# The key comes from the login keychain when a person is running this, and from the
# environment when a workflow is. Both reach the same `sign_update`; only where the key is
# read from differs.
#
# `-s` rather than a key file on disk, deliberately: a file would have to be written,
# chmodded and deleted, and the delete is the step that gets skipped when something fails
# in between. Passing it as an argument keeps the private half out of the filesystem. It is
# visible in this process's argv, which on a single-tenant runner is an acceptable trade
# and on a shared machine would not be — so a person signing locally should leave
# SPARKLE_PRIVATE_KEY unset and let the keychain answer.
# Signs the staged archive into SIGNATURE, from the environment key when set and the keychain otherwise.
sign_archive() {
    if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
        printf '  signing the archive with the key from the environment\n'
        SIGNATURE="$("$SIGN_UPDATE" -s "$SPARKLE_PRIVATE_KEY" "$ARCHIVE_STAGE/$ARCHIVE" 2>/dev/null)" || SIGNATURE=""
    else
        SIGNATURE="$("$SIGN_UPDATE" "$ARCHIVE_STAGE/$ARCHIVE" 2>/dev/null)" || SIGNATURE=""
    fi
}
sign_archive
[[ -n "$SIGNATURE" ]] || fail "$(
    printf 'could not sign %s.\n' "$ARCHIVE"
    if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
        printf '  SPARKLE_PRIVATE_KEY is set, so the key it holds was rejected — it is the\n'
        printf '  wrong key, or truncated. It is the base64 private half that\n'
        printf '  `generate_keys -x` prints, on one line, with nothing around it.'
    else
        printf '  The private key lives in this Mac'"'"'s login keychain. On a new machine run\n'
        printf '    %s\n' "$GENERATE_KEYS"
        printf '  — but note that a *new* key means every installed copy stops accepting\n'
        printf '  updates, because the public half is compiled into them.\n'
        printf '  In a workflow, set SPARKLE_PRIVATE_KEY instead.'
    fi
)"

# The tag.
# ---------------------------------------------------------------------------
# A release is cut by pushing a tag, and .github/workflows/release.yml has already
# checked that tag against the plist before anything was built. So when a tag drove this
# run, that tag IS the release's name and this script's job is to use it, not to invent a
# second one — which is what it used to do, publishing v0.4.0-test.<sha> for a run
# triggered by v0.4.0. Worse, it flattened an -rc tag into the same shape, so the soak
# that release.yml documents (an rc publishes as a prerelease and leaves latest.json
# alone) could never actually happen.
#
# Run by hand with no tag, the version in the plist names the release. Notarisation no
# longer appears here at all: it decides what the notes say and what `gatekeeper` records,
# never what the release is called. Reserving a bare v$VERSION for a notarised build that
# does not exist only ever produced a tag with "test" in it for the build people install.
if [[ -n "${GITHUB_REF_NAME:-}" && "$GITHUB_REF_NAME" == v* ]]; then
    TAG="$GITHUB_REF_NAME"
else
    TAG="v$VERSION"
fi

# v2026.9.14-rc.1 is a candidate; v2026.9.14 is the release. Anything after a hyphen is a
# prerelease marker, GitHub's rule as much as ours: /releases/latest/download/ skips
# a prerelease, so a soak build cannot become what the download button serves.
if [[ "${TAG#v}" == *-* ]]; then
    PRERELEASE=(--prerelease)
    SOAK=yes
else
    PRERELEASE=()
    SOAK=no
fi

IMAGE_SHA256="$(shasum -a 256 "$IMAGE" | cut -d' ' -f1)"
VERIFY_NOTES="$(cat <<EOF
SHA-256 of \`$ASSET\`:

\`\`\`
$IMAGE_SHA256
\`\`\`

Check your download:

\`\`\`
shasum -a 256 ~/Downloads/$ASSET
\`\`\`
EOF
)"

if [[ "$NOTARISED" == "yes" ]]; then
    GATEKEEPER="notarised"
    NOTES="$(cat <<EOF
Notarised by Apple. Opens with a double-click on macOS 26 or later.

$VERIFY_NOTES

Notarisation, after copying the app to Applications:

\`\`\`
spctl -a -t exec -vv /Applications/Uttrflow.app
xcrun stapler validate /Applications/Uttrflow.app
\`\`\`

The first should end in \`accepted\` with \`source=Notarized Developer ID\`; the second in \`The validate action worked!\`.
EOF
)"
else
    GATEKEEPER="unsigned"
    NOTES="$(cat <<EOF
Built from \`$BUILD_COMMIT\` — **not notarised**.

macOS will say the app is damaged. It is not. Once Uttrflow is in your Applications
folder, however it got there, run this once:

\`\`\`
xattr -dr com.apple.quarantine /Applications/Uttrflow.app
\`\`\`

Homebrew quarantines what it installs and has no flag to skip it, so this is needed
after \`brew install --cask uttrflow/tap/uttrflow\` too. Copying the app with scp,
rsync or a USB stick sets no quarantine and needs none of this.

$VERIFY_NOTES

This build is not notarised, so \`spctl\` will say \`rejected\` until it is. The checksum
above is what proves the download is the file that was published.
EOF
)"
fi

printf '  image        %s (%s)\n' "$IMAGE" "$(du -h "$IMAGE" | cut -f1)"
printf '  archive      %s (%s) — signed, what an installed copy will fetch\n' \
    "$ARCHIVE" "$(du -h "$ARCHIVE_STAGE/$ARCHIVE" | cut -f1)"
printf '  version      %s\n' "$VERSION"
printf '  gatekeeper   %s\n' "$GATEKEEPER"
printf '  tag          %s\n' "$TAG"
printf '  repository   %s\n' "$DOWNLOADS_REPO"
if [[ "$SOAK" == "yes" ]]; then
    printf '  latest.json  left alone — %s is a prerelease, so it soaks\n' "$TAG"
else
    printf '  latest.json  will be rewritten to point at this release\n'
    printf '  homebrew     %s\n' "${TAP_REPO:-left alone — this is not the repository the cask names}"
fi
if [[ "$NOTARISED" != "yes" ]]; then
    if [[ "$SOAK" == "yes" ]]; then
        printf '  download     this prerelease address serves an unsigned build; the website stays unchanged\n'
        printf '               macOS will call it damaged; anyone using this tag needs the xattr command\n'
    else
        # Said here rather than left to be discovered on the site, because this is the one
        # consequence that is invisible from the command being typed.
        printf '  download     THIS UNSIGNED BUILD BECOMES uttrflow.com/download\n'
        printf '               macOS will call it damaged; every visitor needs the xattr command\n'
    fi
fi

# Resumes only when the uploaded image is byte-identical to this one, and then signs the uploaded archive rather than this run's rebuild.
RESUME=no
if gh release view "$TAG" --repo "$DOWNLOADS_REPO" >/dev/null 2>&1; then
    REMOTE_STAGE="$(mktemp -d -t uttrflow-remote)"
    gh release download "$TAG" --repo "$DOWNLOADS_REPO" --dir "$REMOTE_STAGE" \
        --pattern "$ASSET" --pattern "$ARCHIVE" >/dev/null 2>&1 || true
    if [[ -f "$REMOTE_STAGE/$ARCHIVE" ]] && cmp -s "$REMOTE_STAGE/$ASSET" "$IMAGE"; then
        RESUME=yes
        cp "$REMOTE_STAGE/$ARCHIVE" "$ARCHIVE_STAGE/$ARCHIVE"
        ARCHIVE_SIZE="$(stat -f%z "$ARCHIVE_STAGE/$ARCHIVE")"
        sign_archive
        [[ -n "$SIGNATURE" ]] || fail "could not sign the $ARCHIVE already published in $TAG"
        rm -rf "$REMOTE_STAGE"
    else
        rm -rf "$REMOTE_STAGE"
        fail "$(
            printf '%s already exists in %s with different assets.\n' "$TAG" "$DOWNLOADS_REPO"
            printf '  Resume only with the exact image that was uploaded. Otherwise bump\n'
            printf '  CFBundleShortVersionString, or delete the release first:\n'
            printf '    gh release delete %s --repo %s --cleanup-tag' "$TAG" "$DOWNLOADS_REPO"
        )"
    fi
fi

if [[ "$DRY_RUN" == "yes" ]]; then
    if [[ "$RESUME" == "yes" ]]; then
        printf '\nDry run — %s already published with matching assets; only the manifest, appcast and Homebrew cask would be written.\n' "$TAG"
    else
        printf '\nDry run — nothing was published.\n'
    fi
    exit 0
fi

# ---------------------------------------------------------------------------
# Publish
# ---------------------------------------------------------------------------

if [[ "$RESUME" == "yes" ]]; then
    step "$TAG already published with matching assets; resuming the feed update"
else
    step "Publishing"

    STAGE="$(mktemp -d -t uttrflow-publish)"
    cp "$IMAGE" "$STAGE/$ASSET"

    cp "$ARCHIVE_STAGE/$ARCHIVE" "$STAGE/$ARCHIVE"

    gh release create "$TAG" "$STAGE/$ASSET" "$STAGE/$ARCHIVE" \
        --repo "$DOWNLOADS_REPO" \
        --title "Uttrflow v$VERSION" \
        --notes "$NOTES" \
        ${PRERELEASE[@]+"${PRERELEASE[@]}"} \
        || fail "could not create the release"
fi

# ---------------------------------------------------------------------------
# The manifest
# ---------------------------------------------------------------------------
# Rewritten by every publish, so the version named on the site matches the file the
# download button serves. The manifest only decorates that URL — it never carries it — so
# a stale or blocked manifest costs a version label rather than the download itself.

if [[ "$SOAK" == "yes" ]]; then
    # The whole point of an rc: it exists to be installed deliberately, by somebody who
    # went looking for it, and must not become what the download button and the updater
    # hand to everybody else. GitHub already skips it for /releases/latest/download/;
    # leaving the manifest and the appcast untouched is the other half of that.
    step "Leaving latest.json and the appcast alone ($TAG is a prerelease)"
else

step "Pointing latest.json at $VERSION"

CLONE="$(mktemp -d -t uttrflow-downloads)"
gh repo clone "$DOWNLOADS_REPO" "$CLONE" -- --depth 1 --quiet \
    || fail "could not clone $DOWNLOADS_REPO"

    SIZE="$SIZE" VERSION="$VERSION" TAG="$TAG" REPO="$DOWNLOADS_REPO" ASSET="$ASSET" \
    GATEKEEPER="$GATEKEEPER" \
    python3 - "$CLONE/latest.json" <<'PY'
import datetime, json, os, sys, pathlib

repo, asset = os.environ["REPO"], os.environ["ASSET"]
manifest = {
    "version": os.environ["VERSION"],
    "published": datetime.datetime.now(datetime.UTC).replace(microsecond=0)
        .isoformat().replace("+00:00", "Z"),
    "notes": f"https://github.com/{repo}/releases/tag/{os.environ['TAG']}",
    "builds": [{
        "os": "macos",
        # arm64 only: Scripts/bundle.sh builds for this Mac's architecture, and the
        # speech stack is Apple Silicon in practice.
        "architecture": "appleSilicon",
        "version": os.environ["VERSION"],
        # The constant, deliberately not the tagged URL — this is the address that goes
        # on keeping when the next version lands.
        "url": f"https://github.com/{repo}/releases/latest/download/{asset}",
        "size": int(os.environ["SIZE"]),
        "requires": "macOS 26",
        "gatekeeper": os.environ["GATEKEEPER"],
    }],
}
pathlib.Path(sys.argv[1]).write_text(json.dumps(manifest, indent=2) + "\n")
PY

# The appcast, beside the manifest. Read by the backend rather than by the app —
# `internal/api/updates.go` explains why the address the app asks is ours and not this
# one — but written here, because this is where a release is made and where the archive
# and its signature exist.
#
# One item, always. An appcast with a history is a feed carrying several answers to "what
# should I install"; Sparkle takes the newest regardless, and the older entries only name
# archives that later releases have replaced.
step "Writing the appcast"

NOTES_URL="https://github.com/$DOWNLOADS_REPO/releases/tag/$TAG"

ARCHIVE_SIZE="$ARCHIVE_SIZE" ARCHIVE_NAME="$ARCHIVE" SIGNATURE="$SIGNATURE" \
    VERSION="$VERSION" BUILD="$BUILD" REPO="$DOWNLOADS_REPO" NOTES_URL="$NOTES_URL" \
    TAG="$TAG" \
    MINIMUM_SYSTEM="26.0" \
    python3 "$SCRIPT_DIR/appcast.py" "$CLONE/appcast.xml" \
    || fail "could not write the appcast"

git -C "$CLONE" add latest.json appcast.xml
if git -C "$CLONE" diff --cached --quiet; then
    echo "  already current"
else
    git -C "$CLONE" commit -q -m "Uttrflow v$VERSION"
    git -C "$CLONE" push -q || fail "could not push latest.json"
    echo "  updated"
fi

# Last, so a tap that cannot be written never holds back the download or the updater.
if [[ -n "$TAP_REPO" ]]; then
    step "Pointing the Homebrew cask at $VERSION"

    tap_fail() {
        fail "$(
            printf '%s\n' "$1"
            printf '  %s is live, but Homebrew still installs the previous version.\n' "$TAG"
            printf '  Run the same publish command again to finish.'
        )"
    }

    TAP_CLONE="$(mktemp -d -t uttrflow-tap)"
    gh repo clone "$TAP_REPO" "$TAP_CLONE" -- --depth 1 --quiet || tap_fail "could not clone $TAP_REPO"

    CASK_FLAGS=()
    [[ "$NOTARISED" == "yes" ]] && CASK_FLAGS+=(--notarised)
    python3 "$SCRIPT_DIR/homebrew_cask.py" "$TAP_CLONE/Casks/uttrflow.rb" --version "$VERSION" \
        --sha256 "$(shasum -a 256 "$IMAGE" | cut -d' ' -f1)" ${CASK_FLAGS[@]+"${CASK_FLAGS[@]}"} \
        || tap_fail "could not update the cask"

    if git -C "$TAP_CLONE" diff --quiet; then
        echo "  already current"
    else
        # The account's no-reply address, so the tap never publishes the address this Mac commits under.
        TAP_EMAIL="$(gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"')" \
            || tap_fail "could not read the GitHub account to commit as"
        git -C "$TAP_CLONE" config user.email "$TAP_EMAIL"
        git -C "$TAP_CLONE" commit -q -a -m "Update uttrflow to $VERSION" || tap_fail "could not commit the cask"
        git -C "$TAP_CLONE" push -q || tap_fail "could not push to $TAP_REPO"
        echo "  updated"
    fi
fi

fi

cat <<EOF

Published Uttrflow v$VERSION.

  release   https://github.com/$DOWNLOADS_REPO/releases/tag/$TAG
EOF

if [[ "$SOAK" == "yes" ]]; then
    cat <<EOF
  download  https://github.com/$DOWNLOADS_REPO/releases/download/$TAG/$ASSET
            (this tag only — a prerelease is not served by /latest/)

uttrflow.com/download and the updater are unchanged. Send the address above to whoever
is soaking it; tag the bare version when it is good.
EOF
else
    cat <<EOF
  download  https://github.com/$DOWNLOADS_REPO/releases/latest/download/$ASSET
            (permanent — it follows every future release)

uttrflow.com/download names this version as soon as the manifest propagates.
EOF
fi

if [[ "$NOTARISED" != "yes" ]]; then
    cat <<EOF

That address now serves an UNSIGNED build. Anyone downloading it through a browser gets
"Uttrflow is damaged and can't be opened" until they run:

  xattr -dr com.apple.quarantine /Applications/Uttrflow.app

Publishing a notarised image of any version replaces it, with no change to the site.
EOF
fi
