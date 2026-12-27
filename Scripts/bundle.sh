#!/usr/bin/env bash
#
# Packages the Uttrflow executable as a signed, self-contained, runnable Uttrflow.app
# in dist/.
#
# SwiftPM builds a bare Mach-O executable. Almost everything the product needs from
# macOS — the microphone, the menu bar, Accessibility, and being remembered by TCC
# between launches — is granted to a *bundle*, not to a binary, so the bundle is not
# packaging polish. It is the thing under test.
#
# Why the build is xcodebuild and not `swift build`
#
# Three of the dependencies the app links carry resources of their own —
# swift-transformers' Hub, swift-crypto's Crypto, and mlx-swift's Cmlx (its compiled
# Metal shader library, default.metallib) — and the build system generates a
# `Bundle.module` accessor for each of them. The accessor `swift build` generates
# knows exactly two places to look:
#
#     <Bundle.main.bundleURL>/swift-transformers_Hub.bundle
#     /Users/<whoever-built-this>/.../.build/.../swift-transformers_Hub.bundle
#
# Neither is usable in a shipped app. Inside a .app, Bundle.main.bundleURL *is* the
# .app, so the first candidate puts the resource bundle beside Contents — and a
# bundle root may hold nothing but Contents, so codesign refuses to seal it ("unsealed
# contents present in the bundle root"). That is a straight either/or: install the
# bundles and the app cannot be signed, sign the app and the bundles cannot be
# installed. The second candidate is an absolute path into the build tree of the
# machine that produced the binary, so on anyone else's Mac it misses too and the
# accessor reaches its `fatalError`. Not at launch — the accessor is only touched when
# a tokeniser is loaded, which is the first time somebody dictates.
#
# Xcode generates a different accessor for the very same package. It tries
# `Bundle.main.resourceURL` first — Contents/Resources, an ordinary, sealable place
# for a bundle to live — and in release it bakes no absolute path at all (its only
# override is an environment variable, behind `#if DEBUG`). So the resource bundles go
# inside Contents/Resources *before* signing, the whole app seals, and it seals with
# everything it needs already in it.
#
# Why the signature is done the way it is
#
# The signature is ad-hoc (`--sign -`): no certificate, no keychain, no password, so
# this runs unattended and on a fresh clone. The catch is that an ad-hoc signature's
# *designated requirement* defaults to the code directory hash:
#
#     designated => cdhash H"d8b105741a15308f1035fbfec733cd4b676daa7f"
#
# That hash changes on every single build. TCC stores the designated requirement
# alongside a grant, so with the default requirement every rebuild is a different app
# as far as macOS is concerned, and the microphone permission the user granted a
# minute ago is gone. That is the whole reason first-run behaviour is so tedious to
# test by hand.
#
# Pinning the requirement to the bundle identifier instead fixes it. Verified here
# across three rebuilds with three different cdhashes: one stable requirement, and
# the grant survives.
#
# Hardened runtime: OFF locally, ON for distribution. That was measured, not assumed —
# see the note above the codesign call and Docs/packaging.md.
set -euo pipefail

fail() {
    echo "error: $*" >&2
    exit 1
}

# The app target depends on UttrflowLocalModel, which links MLX, so every build this
# script produces compiles Cmlx and needs the Metal Toolchain — not only `make
# bakeoff`. Checked before xcodebuild starts, so a Mac missing the optional component
# fails in one line instead of partway through MLX compilation.
metal_toolchain_available() {
    xcrun metal --version >/dev/null 2>&1
}

require_metal_toolchain() {
    metal_toolchain_available || fail "$(
        printf 'Metal Toolchain missing — the app links UttrflowLocalModel, which compiles MLX.\n'
        printf '  Install it with: xcodebuild -downloadComponent MetalToolchain'
    )"
}

adhoc_designated_requirement() {
    printf 'designated => identifier "%s"\n' "$1"
}

developer_id_team_id() {
    local identity="$1"
    if [[ "$identity" =~ \(([A-Z0-9]{10})\)$ ]]; then
        printf '%s\n' "${BASH_REMATCH[1]}"
        return 0
    fi
    return 1
}

developer_id_designated_requirement() {
    local bundle_id="$1"
    local identity="$2"
    local team_id
    team_id="$(developer_id_team_id "$identity")" || return 1
    printf 'designated => anchor apple generic and identifier "%s" and certificate leaf[subject.OU] = "%s"\n' \
        "$bundle_id" "$team_id"
}

expected_designated_requirement() {
    local bundle_id="$1"
    local real_certificate="$2"
    local identity="$3"
    if [[ "$real_certificate" == "yes" ]]; then
        developer_id_designated_requirement "$bundle_id" "$identity"
    else
        adhoc_designated_requirement "$bundle_id"
    fi
}

verify_distribution_requirement() {
    local app="$1"
    local actual="$2"
    local expected="$3"
    local bundle_id="$4"
    local team_id="$5"

    [[ "$actual" == *"identifier \"$bundle_id\""* ]] || return 1
    [[ "$actual" == *"anchor apple generic"* ]] || return 1
    [[ "$actual" == *"certificate leaf[subject.OU] = $team_id"* \
        || "$actual" == *"certificate leaf[subject.OU] = \"$team_id\""* ]] || return 1
    codesign --verify --deep --strict -R "=${expected#designated => }" "$app"
}

assert_requirement() {
    local name="$1"
    local actual="$2"
    local expected="$3"
    [[ "$actual" == "$expected" ]] || fail "$(
        printf '%s requirement mismatch.\n' "$name"
        printf '  expected: %s\n' "$expected"
        printf '  actual:   %s' "$actual"
    )"
}

run_requirement_self_test() {
    local bundle_id="com.uttrflow.Uttrflow"
    local identity="Developer ID Application: Uttrflow, Inc. (ABCDE12345)"
    local distribution_requirement
    local signed_requirement

    assert_requirement "local" \
        "$(expected_designated_requirement "$bundle_id" no "")" \
        'designated => identifier "com.uttrflow.Uttrflow"'
    assert_requirement "development" \
        "$(expected_designated_requirement "$bundle_id.dev" no "")" \
        'designated => identifier "com.uttrflow.Uttrflow.dev"'
    assert_requirement "rehearsal" \
        "$(expected_designated_requirement "$bundle_id" no "")" \
        'designated => identifier "com.uttrflow.Uttrflow"'
    assert_requirement "distribution" \
        "$(expected_designated_requirement "$bundle_id" yes "$identity")" \
        'designated => anchor apple generic and identifier "com.uttrflow.Uttrflow" and certificate leaf[subject.OU] = "ABCDE12345"'

    distribution_requirement="$(expected_designated_requirement "$bundle_id" yes "$identity")"
    csreq -r "=${distribution_requirement#designated => }" -t >/dev/null \
        || fail "the distribution requirement does not compile"
    signed_requirement='designated => identifier "com.uttrflow.Uttrflow" and anchor apple generic and certificate leaf[subject.OU] = ABCDE12345'
    codesign() {
        [[ $# -eq 6 && "$1" == --verify && "$2" == --deep && "$3" == --strict \
            && "$4" == -R && "$5" == '=anchor apple generic and identifier "com.uttrflow.Uttrflow" and certificate leaf[subject.OU] = "ABCDE12345"' \
            && "$6" == mock-app ]]
    }
    verify_distribution_requirement mock-app "$signed_requirement" "$distribution_requirement" "$bundle_id" ABCDE12345 \
        || fail "distribution verification did not pass the expected requirement to codesign"
    if verify_distribution_requirement mock-app 'designated => cdhash H"0123456789"' "$distribution_requirement" "$bundle_id" ABCDE12345; then
        fail "distribution verification accepted an unpinned designated requirement"
    fi
    if verify_distribution_requirement mock-app 'designated => identifier "com.uttrflow.Uttrflow" and anchor apple generic and certificate leaf[subject.OU] = OTHER12345' "$distribution_requirement" "$bundle_id" ABCDE12345; then
        fail "distribution verification accepted a different Team ID"
    fi
    codesign() { return 1; }
    if verify_distribution_requirement mock-app "$signed_requirement" "$distribution_requirement" "$bundle_id" ABCDE12345; then
        fail "distribution verification ignored a failed codesign check"
    fi

    if expected_designated_requirement "$bundle_id" yes "Developer ID Application: Uttrflow, Inc." >/dev/null; then
        fail "distribution requirement accepted an identity without a Team ID"
    fi

    printf 'bundle designated-requirement self-test passed\n'
}

run_metal_toolchain_self_test() {
    xcrun() { return 1; }
    if metal_toolchain_available; then
        fail "metal toolchain probe reported present when xcrun could not find metal"
    fi
    xcrun() { [[ "$1" == metal && "$2" == --version ]]; }
    metal_toolchain_available \
        || fail "metal toolchain probe reported missing when xcrun found metal"
    unset -f xcrun

    printf 'metal toolchain prerequisite self-test passed\n'
}

if [[ "${1:-}" == "--requirement-self-test" ]]; then
    run_requirement_self_test
    run_metal_toolchain_self_test
    exit 0
fi

# ---------------------------------------------------------------------------
# Modes
# ---------------------------------------------------------------------------
#   local        (default) ad-hoc, no hardened runtime. Runs here, keeps TCC grants.
#   development  local, under its own identifier and Application Support folder. Only
#                one Uttrflow build listens for dictation at a time. See Docs/development-build.md.
#   rehearsal    hardened runtime, still ad-hoc. Exercises the runtime with no
#                certificate, because the expensive half of "does the hardened runtime
#                break anything" needs no Developer ID to answer.
#   distribution Developer ID + hardened runtime + secure timestamp. Notarisable.
#
# `--self-test` is not a mode: it builds nothing and proves the resource-bundle and
# text-resource checks still bite, which is why `make verify` can afford to run it.
# See `run_self_test`.
SELF_TEST=no
if [[ "${1:-}" == "--self-test" ]]; then
    SELF_TEST=yes
    shift
fi

MODE="${1:-local}"
case "$MODE" in
    local | development | rehearsal | distribution) ;;
    *) echo "error: unknown mode '$MODE'. Expected local, development, rehearsal or distribution." >&2
       exit 1 ;;
esac

python3 "$(dirname "${BASH_SOURCE[0]}")/crash_reporting_gate.py" environment "$MODE" || exit 1

HARDENED=no
REAL_CERTIFICATE=no
[[ "$MODE" == "rehearsal" ]] && HARDENED=yes
[[ "$MODE" == "distribution" ]] && { HARDENED=yes; REAL_CERTIFICATE=yes; }

# A parameter rather than a constant: whoever ships this is not whoever wrote it.
SIGNING_IDENTITY="${2:-${UTTRFLOW_SIGNING_IDENTITY:-}}"
if [[ "$REAL_CERTIFICATE" == "yes" && -z "$SIGNING_IDENTITY" ]]; then
    {
        printf 'error: distribution mode needs a Developer ID Application identity.\n'
        printf '  pass it:  ./Scripts/bundle.sh distribution "Developer ID Application: NAME (TEAMID)"\n'
        printf '  or set:   export UTTRFLOW_SIGNING_IDENTITY="Developer ID Application: NAME (TEAMID)"\n'
        printf '  list yours: security find-identity -v -p codesigning\n'
    } >&2
    exit 1
fi

PACKAGE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PACKAGE_ROOT"
SCRIPT_DIR="$PACKAGE_ROOT/Scripts"

PRODUCT="Uttrflow"
SCHEME="Uttrflow"
# Xcode's spelling, not SwiftPM's: capitalised, and it names the products directory.
CONFIGURATION="Release"
DERIVED_DATA="$PACKAGE_ROOT/.build/xcode"
PRODUCTS_DIR="$DERIVED_DATA/Build/Products/$CONFIGURATION"
SOURCE_PLIST="Resources/Uttrflow-Info.plist"
ENTITLEMENTS="Resources/Uttrflow.entitlements"
ICON="Resources/AppIcon/uttrflow.icns"

# Reads one key out of a plist, failing if it is absent. Everything the bundle needs
# to know about itself comes from Resources/Uttrflow-Info.plist through this, so the
# identifier and the executable name are stated once and never repeated here.
plist_value() {
    plutil -extract "$1" raw -o - "$2" 2>/dev/null
}

# Every resource bundle the binary asks for, one name per line. Check 4 reads this.
#
# A whole `strings` line and nothing less. A `Bundle.module` accessor asks for its own
# bundle by name — `<Package>_<Target>.bundle`, a string literal with nothing else in it —
# so a line carrying anything besides that name is not one of them. Matching a substring
# instead read `surface.bundle` out of `WHERE surface.bundle_id = ?`, which is a column,
# and failed the build over a bundle no accessor has ever asked for.
#
# The `|| true` is load-bearing under `set -o pipefail`: grep exits 1 when it matches
# nothing, and "this binary needs no resource bundles" is a legitimate answer, not a
# build failure.
required_bundle_names() {
    strings -a "$1" | { grep -xE '[A-Za-z0-9_+-]+\.bundle' || true; } | LC_ALL=C sort -u
}

# Of those names, the ones the given Resources directory does not hold.
missing_resource_bundles() {
    local binary="$1" resources="$2" name
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        [[ -d "$resources/$name" ]] || printf '%s\n' "$name"
    done < <(required_bundle_names "$binary")
}

# Text files that are intentional app resources. Paths are relative to the app bundle,
# so a file with an allowed name in an unexpected location is still rejected.
ALLOWED_TEXT_RESOURCES=(
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/LICENSE-bip39.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/bip39-english.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/abbreviations.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/aside-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/clause-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/cldr-en-spellout.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/cmudict-LICENSE.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/correction-triggers.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/credential-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/field-kinds.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/formula-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/function-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/hindi-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/html-boolean-attributes.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/html-elements.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/kinship-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/layout-series-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/letter-sounds.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/mark-spacing.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/meaning-swaps.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/name-particles.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/number-cues.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/number-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/phoneme-classes.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/quantity-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/recogniser-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/romanised-variants.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/software-senses.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/sound-keys.txt"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/spoken-commands.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/sql-words.json"
    "Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/technical-lexicon.json"
    "Contents/Resources/Uttrflow_UttrflowUX.bundle/Contents/Resources/PropertyValueAliases.txt"
    "Contents/Resources/Uttrflow_UttrflowUX.bundle/Contents/Resources/ScriptExtensions.txt"
    "Contents/Resources/Uttrflow_UttrflowUX.bundle/Contents/Resources/Scripts.txt"
    "Contents/Resources/Uttrflow_UttrflowUX.bundle/Contents/Resources/confusables.txt"
    "Contents/Resources/Uttrflow_Uttrflow.bundle/Contents/Resources/BricolageGrotesque-OFL.txt"
    "Contents/Resources/Uttrflow_Uttrflow.bundle/Contents/Resources/InstrumentSerif-OFL.txt"
    "Contents/Resources/Uttrflow_Uttrflow.bundle/Contents/Resources/InterTight-OFL.txt"
    "Contents/Resources/Uttrflow_Uttrflow.bundle/Contents/Resources/Outfit-OFL.txt"
    "Contents/Resources/swift-transformers_Hub.bundle/Contents/Resources/gpt2_tokenizer_config.json"
    "Contents/Resources/swift-transformers_Hub.bundle/Contents/Resources/t5_tokenizer_config.json"
    "Contents/Frameworks/Sentry.framework/Versions/A/Modules/Sentry.swiftmodule/arm64-apple-macos.abi.json"
    "Contents/Frameworks/Sentry.framework/Versions/A/Modules/Sentry.swiftmodule/arm64e-apple-macos.abi.json"
    "Contents/Frameworks/Sentry.framework/Versions/A/Modules/Sentry.swiftmodule/x86_64-apple-macos.abi.json"
)

is_allowed_text_resource() {
    local candidate="$1" allowed
    for allowed in "${ALLOWED_TEXT_RESOURCES[@]}"; do
        [[ "$candidate" == "$allowed" ]] && return 0
    done
    return 1
}

unapproved_text_resources() {
    local app="$1" file relative
    while IFS= read -r -d '' file; do
        relative="${file#"$app"/}"
        is_allowed_text_resource "$relative" || printf '%s\n' "$relative"
    done < <(find "$app" \( -type f -o -type l \) \
        \( -iname '*.jsonl' -o -iname '*.json' -o -iname '*.txt' -o -iname '*.csv' \) -print0)
}

write_crash_reporting_configuration() {
    local mode="$1" plist="$2"
    if [[ "$mode" != "development" && -n "${SENTRY_DSN:-}" ]]; then
        /usr/libexec/PlistBuddy -c "Add :SentryDSN string $SENTRY_DSN" "$plist" >/dev/null \
            || fail "could not write SentryDSN into Info.plist"
        echo "Crash reporting: DSN written into Info.plist (reports still wait for the user's opt-in)."
    else
        echo "Crash reporting: no DSN, so this build never starts the crash reporter."
    fi
}

# Proves check 4 still bites, without a build: `strings -a` reads any file, so the
# fixture is simply the lines a binary carries — the two accessor names this app really
# links, the SQL that was once mistaken for a third, and a path that names a bundle it
# does not ask for.
run_self_test() {
    local root binary resources expected found app unapproved extension file
    root="$(mktemp -d -t uttrflow-bundle-self-test)"
    trap 'rm -rf "$root"' RETURN
    binary="$root/Uttrflow"
    resources="$root/Resources"
    mkdir -p "$resources/Uttrflow_Uttrflow.bundle" "$resources/swift-transformers_Hub.bundle"
    cat > "$binary" <<'FIXTURE'
Uttrflow_Uttrflow.bundle
swift-transformers_Hub.bundle
%@.bundle
.bundle
WHERE surface.bundle_id = ? AND surface.role = ? AND surface.locator = ? AND entry.text = ?
SELECT entry.id FROM entry JOIN surface ON surface.bundle = ?
/Users/whoever/.build/release/some-package_SomeTarget.bundle/Contents/Resources
FIXTURE

    expected=$'Uttrflow_Uttrflow.bundle\nswift-transformers_Hub.bundle'
    found="$(required_bundle_names "$binary")"
    [[ "$found" == "$expected" ]] || fail "$(
        printf 'the self-test read the wrong names out of its fixture.\n'
        printf '  expected: %s\n' "${expected//$'\n'/ }"
        printf '  found:    %s' "${found//$'\n'/ }"
    )"

    [[ -z "$(missing_resource_bundles "$binary" "$resources")" ]] \
        || fail "the fixture holds both bundles the check asks for and the check objected anyway"

    rm -rf "$resources/swift-transformers_Hub.bundle"
    [[ "$(missing_resource_bundles "$binary" "$resources")" == "swift-transformers_Hub.bundle" ]] \
        || fail "$(
        printf 'a required bundle was taken out of Resources and the check still passed.\n'
        printf '  That is the one failure it exists to catch, so it is now worth nothing.'
    )"

    app="$root/Fixture.app"
    mkdir -p "$app/Contents/Resources"
    for file in "${ALLOWED_TEXT_RESOURCES[@]}"; do
        mkdir -p "$app/$(dirname "$file")"
        : > "$app/$file"
    done
    [[ -z "$(unapproved_text_resources "$app")" ]] \
        || fail "the fixture contains only named app resources and the check rejected one"

    for extension in jsonl json txt csv; do
        file="Contents/Resources/corpus.$extension"
        : > "$app/$file"
        unapproved="$(unapproved_text_resources "$app")"
        [[ "$unapproved" == "$file" ]] || fail "the check did not reject $file in the fixture bundle"
        rm "$app/$file"
    done

    printf 'bundle.sh: the resource-bundle check reads accessor names rather than any text\n'
    printf '           ending in .bundle, rejects unapproved fixture files, and allows only\n'
    printf '           named text and JSON app resources.\n'
}

run_core_resource_self_test() {
    local root app file bundled unapproved
    root="$(mktemp -d -t uttrflow-core-resource-self-test)"
    trap 'rm -rf "$root"' RETURN
    app="$root/Fixture.app"
    mkdir -p "$app/Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources"
    while IFS= read -r -d '' file; do
        bundled="Contents/Resources/Uttrflow_UttrflowCore.bundle/Contents/Resources/$(basename "$file")"
        : > "$app/$bundled"
    done < <(find "$PACKAGE_ROOT/Sources/UttrflowCore/Resources" -type f \
        \( -iname '*.json' -o -iname '*.txt' \) -print0)
    unapproved="$(unapproved_text_resources "$app")"
    [[ -z "$unapproved" ]] \
        || fail "the Core runtime resources are absent from the packaging inventory: $unapproved"
}

run_crash_configuration_self_test() {
    local root mode value plist found
    root="$(mktemp -d -t uttrflow-crash-configuration-self-test)"
    trap 'rm -rf "$root"' RETURN
    plist="$root/Info.plist"
    for mode in development local rehearsal; do
        for value in '' 'synthetic-dsn-marker'; do
            printf '<?xml version="1.0"?><plist version="1.0"><dict/></plist>\n' > "$plist"
            SENTRY_DSN="$value" write_crash_reporting_configuration "$mode" "$plist" >/dev/null
            found="$(plutil -extract SentryDSN raw -o - "$plist" 2>/dev/null || true)"
            if [[ "$mode" == development || -z "$value" ]]; then
                [[ -z "$found" ]] || fail "the optional DSN policy wrote a key it must omit"
            else
                [[ "$found" == "$value" ]] || fail "the optional DSN policy changed its configured value"
            fi
        done
    done
    printf 'bundle.sh: development omits the DSN; local and rehearsal keep it optional.\n'
}

if [[ "$SELF_TEST" == "yes" ]]; then
    python3 "$SCRIPT_DIR/bundle_dsn_test.py" || fail "distribution DSN self-test failed"
    python3 "$SCRIPT_DIR/bundle_products_test.py" || fail "resource product selection self-test failed"
    run_self_test
    run_core_resource_self_test
    run_crash_configuration_self_test
    exit 0
fi

for required in "$SOURCE_PLIST" "$ENTITLEMENTS" "$ICON"; do
    [[ -f "$required" ]] || fail "missing $required"
done

BUNDLE_ID="$(plist_value CFBundleIdentifier "$SOURCE_PLIST")" \
    || fail "$SOURCE_PLIST has no CFBundleIdentifier"
EXECUTABLE="$(plist_value CFBundleExecutable "$SOURCE_PLIST")" \
    || fail "$SOURCE_PLIST has no CFBundleExecutable"

# The development build is the shipping Info.plist with three keys changed, rather than a
# second plist to keep in step with it. A distinct identifier is the whole mechanism: it
# gives the build its own defaults domain and Application Support folder, its own Keychain
# items, and its own TCC grants. Installing it does not replace the shipped app, and only
# one build listens for dictation at a time. Its update feed is removed because a
# development build that installed the release would replace itself with the release.
APP_NAME="$PRODUCT"
if [[ "$MODE" == "development" ]]; then
    APP_NAME="Uttrflow-Dev"
    DEVELOPMENT_PLIST="$(mktemp -t uttrflow-development-info)"
    cp "$SOURCE_PLIST" "$DEVELOPMENT_PLIST"
    plutil -replace CFBundleIdentifier -string "$BUNDLE_ID.dev" "$DEVELOPMENT_PLIST" >/dev/null \
        || fail "could not give the development build its own identifier"
    plutil -replace CFBundleName -string "Uttrflow Dev" "$DEVELOPMENT_PLIST" >/dev/null \
        || fail "could not name the development build"
    plutil -remove SUFeedURL "$DEVELOPMENT_PLIST" >/dev/null 2>&1 || true
    plutil -remove SUPublicEDKey "$DEVELOPMENT_PLIST" >/dev/null 2>&1 || true
    plutil -remove SUEnableAutomaticChecks "$DEVELOPMENT_PLIST" >/dev/null 2>&1 || true
    # Without this, OnboardingAccountLayer.forThisBuild() finds the production backend anyway.
    plutil -remove UttrflowBackendURL "$DEVELOPMENT_PLIST" >/dev/null 2>&1 || true
    SOURCE_PLIST="$DEVELOPMENT_PLIST"
    BUNDLE_ID="$(plist_value CFBundleIdentifier "$SOURCE_PLIST")" \
        || fail "the development Info.plist lost its CFBundleIdentifier"
fi
APP="dist/$APP_NAME.app"

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
# The script builds rather than the Makefile, so that `./Scripts/bundle.sh` on its own
# produces the same bundle `make app` does. Scripts/coverage.sh runs its own `swift
# test` for the same reason.
#
# The Makefile exports DEVELOPER_DIR; run standalone, the script has to pick one
# itself. An existing choice is left alone so a second toolchain can be pointed at.

if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
command -v xcodebuild >/dev/null 2>&1 \
    || fail "xcodebuild is not on PATH — the full Xcode is required, the Command Line Tools alone will not do"
require_metal_toolchain

# -scheme Uttrflow builds the app target's own dependency graph, which includes
# UttrflowLocalModel and therefore MLX — so Cmlx is compiled here too, not only by
# `make bakeoff`. Package *resolution* still fetches every dependency the manifest
# names, MLX included, so the first run on a fresh clone spends a while in the network.
echo "Building $SCHEME ($CONFIGURATION) with xcodebuild — a few minutes from cold."

# The manifest pins in-process dependencies exactly; release builds use only the reviewed lockfile.
# ENABLE_CODE_COVERAGE=NO, because a Release build of this package is instrumented
# unless it is told not to be. Nothing in Package.swift asks for coverage; the scheme
# xcodebuild generates for a package brings it, and it does not confine itself to the test
# action. A shipped build came out with 6,869 profiling counters, nine `__llvm_prf` and
# `__llvm_cov` sections, the profile runtime linked and `default.profraw` baked in — so
# every property getter incremented a counter and the app tried to write a profile when it
# quit. Turning it off takes the binary from 21.2 MB to 15.5 MB: more than a quarter of
# what a user downloads, spent on measurement nobody was collecting.
#
# This one setting is enough, and it is the only one here for that reason.
# `SWIFT_ENABLE_CODE_COVERAGE=NO` alone changes nothing — measured, 21.2 MB and 6,885
# counters — so a build that also passed it would be teaching the next reader something
# untrue. Step 11 below proves this is still working, since a setting that quietly stops
# applying looks exactly like one that was never needed.
BUILD_DESCRIPTION_STARTED="$(date +%s)"
BUILD_DESCRIPTION_SNAPSHOT="$(mktemp "${TMPDIR:-/tmp}/uttrflow-xcode-description.XXXXXX")"
trap 'rm -f "$BUILD_DESCRIPTION_SNAPSHOT"' EXIT
python3 "$SCRIPT_DIR/bundle_products.py" \
    "$DERIVED_DATA" "$PACKAGE_ROOT" "$PRODUCTS_DIR" "$SCHEME" \
    --since "$BUILD_DESCRIPTION_STARTED" --snapshot-out "$BUILD_DESCRIPTION_SNAPSHOT" \
    || fail "could not snapshot Xcode build descriptions"
xcodebuild \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath "$DERIVED_DATA" \
    -disableAutomaticPackageResolution \
    -onlyUsePackageVersionsFromResolvedFile \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    ENABLE_CODE_COVERAGE=NO \
    DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
    -quiet \
    -jobs 4 \
    build \
    || fail "xcodebuild failed — rerun without -quiet in this script to see the whole log"

BUILT_BINARY="$PRODUCTS_DIR/$PRODUCT"
[[ -f "$BUILT_BINARY" ]] || fail "$(
    printf 'no executable at %s\n' "$BUILT_BINARY"
    printf '  xcodebuild reported success, so the products directory is not where this\n'
    printf '  script expects it. What is actually under Build/Products:\n'
    find "$DERIVED_DATA/Build/Products" -maxdepth 1 -mindepth 1 2>/dev/null \
        | sed 's/^/    /' || printf '    (nothing)\n'
)"

# ---------------------------------------------------------------------------
# Assemble
# ---------------------------------------------------------------------------
# Built from scratch every time. Signing seals the bundle's contents, so a file left
# behind by a previous layout is not inert — it invalidates the signature.

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# The name in MacOS/ is what CFBundleExecutable has to match, so take it from there.
cp "$BUILT_BINARY" "$APP/Contents/MacOS/$EXECUTABLE"
cp "$SOURCE_PLIST" "$APP/Contents/Info.plist"

# Keeps the Release dSYM beside the bundle, not in it, so a crash report can be symbolicated against the exact binary.
DSYM="$PRODUCTS_DIR/$PRODUCT.dSYM"
if [[ -d "$DSYM" ]]; then
    rm -rf "dist/$APP_NAME.app.dSYM"
    ditto "$DSYM" "dist/$APP_NAME.app.dSYM"
fi

# Drops the linker's debug map and local symbols from the shipped copy: 35 MB of a 78 MB binary,
# and the build tree's paths with them. The dSYM above holds the same, under the same UUID.
strip -S -x "$APP/Contents/MacOS/$EXECUTABLE" \
    || fail "could not strip debug symbols from the shipped binary"

# The crash reporter's DSN, only from the environment and never in a development build; see Docs/crash-reporting.md.
write_crash_reporting_configuration "$MODE" "$APP/Contents/Info.plist"

# The commit this bundle was built from, stamped into the bundle itself.
#
# publish.sh used to tag the release with whatever the checkout's HEAD happened to be
# when somebody ran it — which is not necessarily what is inside the image. A release
# named for one commit and built from another is a release nobody can reason about
# afterwards, and that is exactly what happened with v0.1.0-test.8c29f54: the tag was
# right, and it was published an hour after the commit that would have made the build
# work. Reading it back out of the image is the only way for the tag to be a fact about
# the artifact rather than about the terminal it was published from.
BUILD_COMMIT="$(git rev-parse --short HEAD 2>/dev/null || printf 'unknown')"
if ! git diff --quiet HEAD 2>/dev/null; then
    BUILD_COMMIT="$BUILD_COMMIT-dirty"
fi
/usr/libexec/PlistBuddy -c "Add :UttrflowBuildCommit string $BUILD_COMMIT" \
    "$APP/Contents/Info.plist" >/dev/null
cp "$ICON" "$APP/Contents/Resources/$(basename "$ICON")"

# Eight bytes the Finder still reads before it parses the Info.plist: an application
# with no creator code.
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Resource bundles come from this scheme's build description, not other cached schemes.
RESOURCE_BUNDLES=()
BUILD_DESCRIPTION_ARGUMENTS=(--since "$BUILD_DESCRIPTION_STARTED")
if [[ -n "${BUILD_DESCRIPTION_SNAPSHOT:-}" ]]; then
    BUILD_DESCRIPTION_ARGUMENTS+=(--snapshot "$BUILD_DESCRIPTION_SNAPSHOT")
fi
RESOURCE_BUNDLE_PATHS="$(python3 "$SCRIPT_DIR/bundle_products.py" \
    "$DERIVED_DATA" "$PACKAGE_ROOT" "$PRODUCTS_DIR" "$SCHEME" \
    "${BUILD_DESCRIPTION_ARGUMENTS[@]}")" || fail "could not select the app's resource products"
while IFS= read -r bundle; do
    [[ -n "$bundle" ]] || continue
    RESOURCE_BUNDLES+=("$bundle")
done <<< "$RESOURCE_BUNDLE_PATHS"

for bundle in ${RESOURCE_BUNDLES[@]+"${RESOURCE_BUNDLES[@]}"}; do
    # Into Contents/Resources, which is where the Xcode-generated accessor looks
    # first, and which — unlike the bundle root — codesign is willing to seal.
    cp -R "$bundle" "$APP/Contents/Resources/"
done

# Every framework the binary links, discovered the same way and for the same reason.
#
# Sparkle is the first dependency that is a framework rather than a static library with
# a resource bundle, and it exposed a hole this script had all along: it copied what a
# `Bundle.module` accessor needs and nothing else, then reported success. The app it
# produced died at launch with a dyld error — after printing a summary saying the
# signature verified `--deep --strict`, which it did. Check 6 below is the other half.
#
# `ditto` rather than `cp -R`: a framework is a tree of symlinks (Versions/Current, and
# the flat names beside it), and `cp -R` resolves them into copies — which triples the
# size and, worse, breaks the seal, because the signature Sparkle shipped covers a
# symlink where the copy now holds a file.
FRAMEWORKS=()
while IFS= read -r framework; do
    FRAMEWORKS+=("$framework")
done < <(find "$PRODUCTS_DIR" -maxdepth 1 -mindepth 1 -type d -name '*.framework' | LC_ALL=C sort)

if (( ${#FRAMEWORKS[@]} > 0 )); then
    mkdir -p "$APP/Contents/Frameworks"
    for framework in "${FRAMEWORKS[@]}"; do
        ditto "$framework" "$APP/Contents/Frameworks/$(basename "$framework")"
    done

    # The linker wrote `@rpath/Sparkle.framework/...` into the binary but the only rpath
    # it left is the one SwiftPM needs for its own layout. Added here, to the copy, and
    # before signing: `install_name_tool` rewrites the load commands, which invalidates
    # any signature already on it.
    install_name_tool -add_rpath "@executable_path/../Frameworks" \
        "$APP/Contents/MacOS/$EXECUTABLE" 2>/dev/null \
        || fail "could not point the binary at Contents/Frameworks"
fi

# ---------------------------------------------------------------------------
# Sign
# ---------------------------------------------------------------------------
# --options runtime is intentionally absent.
#
# The hardened runtime buys us nothing here and costs us the one failure we can least
# afford. It is a prerequisite for notarisation, which an ad-hoc signature can never
# pass anyway; what it changes today is that it makes the audio-input entitlement
# load-bearing, and a mismatch there denies the microphone *silently* — no prompt, no
# error, nothing to distinguish it from the user choosing Deny. Without the hardened
# runtime, microphone access is gated by TCC and the Info.plist usage string alone,
# which fail loudly and visibly when they are wrong.
#
# So: least likely to silently deny the microphone wins. The entitlement is still
# embedded (harmless when unenforced) so that adding --options runtime later, with a
# real certificate, is a one-word change that cannot regress the microphone.
#
# --deep is absent too, and deliberately so. The resource bundles now in
# Contents/Resources are real bundles with their own Contents/Info.plist, so it is a
# fair question whether they need signatures of their own. They do not: none declares
# a CFBundleExecutable, so codesign classifies them as resources rather than as nested
# code, seals every file inside them into Contents/_CodeSignature/CodeResources, and
# --deep changes nothing. Checked by signing both ways — the resulting app verifies
# identically, and editing a byte inside either bundle fails --verify --deep --strict
# in both. Leaving --deep out keeps the signing call the one thing it should be.

# What the hardened runtime actually does, measured on macOS 26.5.1 rather than feared:
#
# On a Mac that has ALREADY granted this identifier the microphone, the hardened runtime
# changes nothing, with or without the audio-input entitlement. That is exactly why this
# is dangerous to reason about — it is unreproducible on the machine that built the app.
#
# On a Mac seeing Uttrflow for the first time, a hardened build WITHOUT the entitlement
# does not prompt and does not error: requestAccess returns false immediately, the engine
# starts, buffers arrive, and every sample is exactly 0.0. macOS writes no TCC record at
# all. From the user's chair that is indistinguishable from having pressed Deny.
#
# With the entitlement present, the hardened runtime changes nothing there either: the
# prompt appears, the grant is recorded, real audio arrives.
#
# So the risk is entirely conditional on the entitlement being absent — and check 7 below
# refuses to ship a bundle that has lost it. The old position was to leave the runtime off
# for ever, which paid a permanent cost (an app nobody can be given, since notarisation
# requires it) to avoid a failure one check prevents.
# Rehearsal is ad-hoc *and* hardened, and that pair cannot load an embedded framework:
# library validation requires the app and the code it loads to share a Team ID, and an
# ad-hoc signature has none. The app dies at launch with "different Team IDs".
#
# So rehearsal — and only rehearsal — signs with library validation turned off, using a
# copy of the entitlements rather than the file itself, so the exception cannot leak into
# a build anybody receives. A distribution build needs nothing: the app and every nested
# piece of Sparkle carry the same Developer ID, and the check passes on its merits.
if [[ "$MODE" == "rehearsal" && -d "$APP/Contents/Frameworks" ]]; then
    REHEARSAL_ENTITLEMENTS="$(mktemp -t uttrflow-rehearsal-entitlements)"
    # A copy of the real file with one key added, so the rehearsal still carries every
    # entitlement the shipping build does — the microphone above all, which is the thing
    # this mode exists to rehearse.
    cp "$ENTITLEMENTS" "$REHEARSAL_ENTITLEMENTS"
    # Two things about this one line, both found the hard way. `-insert`, not
    # `-replace`: replace only rewrites a key that is already present, and this one
    # deliberately is not. And the dots are escaped, because plutil reads a key path
    # where `.` means nesting — unescaped it goes looking for a key "com" holding a key
    # "apple", finds neither, and says "Key path not found" about a key that is simply
    # not spelled the way it was asked for.
    plutil -insert 'com\.apple\.security\.cs\.disable-library-validation' -bool true \
        "$REHEARSAL_ENTITLEMENTS" >/dev/null \
        || fail "could not derive the rehearsal entitlements"
    ENTITLEMENTS="$REHEARSAL_ENTITLEMENTS"
    printf 'Rehearsal: library validation disabled, because an ad-hoc signature has no\n'
    printf '  Team ID for the embedded framework to match. A distribution build does not\n'
    printf '  do this and does not need to — check 4c refuses one that carries it.\n\n'
fi

REQUIREMENT="$(expected_designated_requirement "$BUNDLE_ID" "$REAL_CERTIFICATE" "$SIGNING_IDENTITY")" \
    || fail "$(
        printf 'could not derive the expected distribution designated requirement.\n'
        printf '  Pass a Developer ID Application identity ending in its Team ID, for example:\n'
        printf '  Developer ID Application: NAME (TEAMID)'
    )"

COMMON_ARGS=(--force --identifier "$BUNDLE_ID" --entitlements "$ENTITLEMENTS")

if [[ "$REAL_CERTIFICATE" == "yes" ]]; then
    # No --requirements here on purpose. Developer ID's default designated requirement
    # already pins identifier AND team, so TCC grants survive a rebuild for free; a
    # hand-written bare `identifier "..."` would replace that with something weaker.
    #
    # --timestamp (not =none) contacts Apple's timestamp authority, so this step needs
    # the network. Notarisation rejects a signature without a secure timestamp.
    COMMON_ARGS+=(--sign "$SIGNING_IDENTITY" --timestamp)
    SIGNATURE_SUMMARY="Developer ID, hardened runtime, secure timestamp, verifies --deep --strict"
else
    COMMON_ARGS+=(--sign - --requirements "=$REQUIREMENT" --timestamp=none)
    SIGNATURE_SUMMARY="ad-hoc, no hardened runtime, verifies --deep --strict"
fi

[[ "$HARDENED" == "yes" ]] && COMMON_ARGS+=(--options runtime)
[[ "$MODE" == "rehearsal" ]] && SIGNATURE_SUMMARY="ad-hoc, hardened runtime, verifies --deep --strict — NOT distributable"

# Nested code first, and from the inside out. A signature seals what is beneath it, so
# signing the app before the framework inside it seals a signature that is about to be
# replaced — and `codesign --verify --deep` then fails on the app, not on the thing that
# actually changed.
#
# Sparkle arrives already signed, by the Sparkle project. That is enough for an ad-hoc
# build and is not enough for a distributed one: notarisation requires every piece of
# nested code to carry the *same* Developer ID as the app around it. Re-signing here
# costs nothing on an ad-hoc build and is the difference between a notarisable app and a
# rejection on the day the certificate exists.
#
# Without `--entitlements`: our entitlements say this program records audio. Sparkle's
# helpers do not, and an entitlement granted to code that has no use for it is exactly
# the kind of thing the hardened runtime exists to stop.
NESTED_ARGS=(--force)
[[ "$REAL_CERTIFICATE" == "yes" ]] \
    && NESTED_ARGS+=(--sign "$SIGNING_IDENTITY" --timestamp) \
    || NESTED_ARGS+=(--sign - --timestamp=none)
[[ "$HARDENED" == "yes" ]] && NESTED_ARGS+=(--options runtime)

for framework in "$APP/Contents/Frameworks/"*.framework; do
    [[ -d "$framework" ]] || continue
    VERSIONED="$framework/Versions/Current"
    [[ -d "$VERSIONED" ]] || VERSIONED="$framework"

    # Deepest first: the XPC services, then the helper app, then the loose executables
    # beside them, then the versioned directory that contains the lot.
    while IFS= read -r nested; do
        [[ -n "$nested" ]] || continue
        codesign "${NESTED_ARGS[@]}" "$nested" \
            || fail "could not sign $nested"
    done < <(
        find "$VERSIONED/XPCServices" -maxdepth 1 -mindepth 1 -name '*.xpc' 2>/dev/null
        find "$VERSIONED" -maxdepth 1 -mindepth 1 -name '*.app' 2>/dev/null
        find "$VERSIONED" -maxdepth 1 -mindepth 1 -type f -perm -u+x 2>/dev/null
    )

    codesign "${NESTED_ARGS[@]}" "$VERSIONED" || fail "could not sign $framework"
done

codesign "${COMMON_ARGS[@]}" "$APP"

# ---------------------------------------------------------------------------
# Verify
# ---------------------------------------------------------------------------
# Nothing below is a formality. Each check catches a failure that is otherwise found
# at runtime, by a person, holding a microphone key that does nothing.

# 1. Every Info.plist key the app cannot start, or cannot record, without. Checked on
#    the assembled bundle rather than the source file, because it is the copy that runs.
for key in CFBundleIdentifier CFBundleExecutable CFBundleName CFBundlePackageType \
    CFBundleShortVersionString CFBundleVersion LSMinimumSystemVersion LSUIElement \
    NSMicrophoneUsageDescription; do
    plist_value "$key" "$APP/Contents/Info.plist" >/dev/null \
        || fail "Info.plist in the bundle is missing $key"
done

# 1b. The pair that decides whether this build talks to the real service at all.
#
#     `OnboardingAccountLayer.forThisBuild()` needs BOTH an address in the Info.plist and
#     a release public key compiled in. With either missing it silently wires up the
#     development stub, whose sign-in opens a host in the .invalid domain and whose
#     entitlement key is minted per process — so the cached profile is rejected on the
#     next launch and dictation is refused until somebody signs in again, for ever.
#
#     That build shipped. v0.1.0-test.8c29f54 was cut 57 minutes before the commit that
#     added the plist key, and it was the download on the website until somebody mounted
#     the disk image and looked. Nothing in this script objected, which is why this exists.
#
#     Only for a build meant to leave this Mac: a development build with neither value is
#     exactly what a developer wants, and is the reason the fallback exists at all.
if [[ "$HARDENED" == "yes" ]]; then
    plist_value UttrflowBackendURL "$APP/Contents/Info.plist" >/dev/null \
        || fail "Info.plist has no UttrflowBackendURL, so this build would sign in against nothing"

    RELEASE_KEY="$(grep -o 'releasePublicKeyBase64 = "[^"]*"' \
        "Sources/UttrflowAccount/EntitlementSignature.swift" 2>/dev/null \
        | sed 's/.*"\(.*\)"/\1/')"
    if [[ -z "$RELEASE_KEY" ]]; then
        fail "could not read releasePublicKeyBase64 to check the binary against it"
    fi
    # `grep -a` on the binary rather than piping `strings`: one process fewer, and no
    # dependency on a tool whose absence would look exactly like a missing key.
    grep -aqF "$RELEASE_KEY" "$APP/Contents/MacOS/$EXECUTABLE" \
        || fail "the binary does not carry the release entitlement key, so it would reject every entitlement"
fi

# 2. CFBundleExecutable against the file that is actually there. A mismatch is a
#    bundle that will not launch at all.
[[ -x "$APP/Contents/MacOS/$EXECUTABLE" ]] \
    || fail "CFBundleExecutable is '$EXECUTABLE' but Contents/MacOS/$EXECUTABLE is not there"

# 3. Nothing but Contents in the bundle root. This is the old failure, kept as a check
#    so it cannot come back quietly: anything else here — a resource bundle above all —
#    is what macOS calls unsealed content, and it makes step 5 fail.
STRAY_ROOT_ENTRIES="$(find "$APP" -maxdepth 1 -mindepth 1 ! -name Contents)"
[[ -z "$STRAY_ROOT_ENTRIES" ]] || fail "$(
    printf 'the bundle root holds more than Contents:\n'
    printf '%s\n' "$STRAY_ROOT_ENTRIES" | sed 's/^/    /'
    printf '  macOS will not seal a bundle root with anything beside Contents in it.'
)"

# 4. Every resource bundle the shipped binary asks for is in Contents/Resources.
#    This is the check that makes the app genuinely self-contained, and the reason it
#    reads the *binary* rather than counting what got copied: the accessor's bundle
#    name is a string literal compiled into the executable, so this asks the same
#    question the accessor will ask at runtime, and an app that ships no bundles at
#    all cannot pass it by having nothing to check.
#    `required_bundle_names` says what counts as one, and `./Scripts/bundle.sh
#    --self-test` proves this still fails when a bundle is missing.
MISSING_BUNDLES="$(missing_resource_bundles "$APP/Contents/MacOS/$EXECUTABLE" "$APP/Contents/Resources")"
[[ -z "$MISSING_BUNDLES" ]] || fail "$(
    printf 'the binary looks for %s and it is not in Contents/Resources.\n' "${MISSING_BUNDLES//$'\n'/, }"
    printf '  Its Bundle.module accessor would reach fatalError the first time that\n'
    printf '  dependency is used — on the dictation path, not at launch, so nothing\n'
    printf '  short of dictating would have found it.\n'
    printf '  Built bundles were: %s' "${RESOURCE_BUNDLES[*]:-<none>}"
)"

# 4a. The updater is configured, or it is honestly absent.
#
#     A feed address with no key beside it is the dangerous half of this feature on its
#     own: Sparkle would have nothing to check a download against. The placeholder in
#     Resources/Uttrflow-Info.plist contains spaces and so cannot be mistaken for one,
#     and this refuses to ship it.
FEED_URL="$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "$APP/Contents/Info.plist" 2>/dev/null || true)"
PUBLIC_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$APP/Contents/Info.plist" 2>/dev/null || true)"
if [[ -n "$FEED_URL" ]]; then
    # https, or http to this machine — the loopback address is what makes an update
    # rehearsable end to end on one Mac. Distribution builds may not ship that address.
    FEED_KIND="$(python3 "$SCRIPT_DIR/update_feed_gate.py" classify "$FEED_URL" 2>&1)" \
        || fail "$FEED_KIND"
    if [[ "$FEED_KIND" == "local" && "$MODE" == "distribution" ]]; then
        fail "$(
            printf 'distribution builds must not use a local update feed: %s\n' "$FEED_URL"
            printf '  Local feeds are for rehearsing updates on one Mac; a public build\n'
            printf '  would strand installed copies on an address only the release Mac can serve.'
        )"
    fi
    python3 "$SCRIPT_DIR/update_feed_gate.py" check-key "$PUBLIC_KEY" >/dev/null 2>&1 || fail "$(
        printf 'SUFeedURL is set and SUPublicEDKey is not a key.\n'
        printf '  An update feed with nothing to verify downloads against installs\n'
        printf '  whatever it is handed. Run generate_keys and paste the public half\n'
        printf '  into Resources/Uttrflow-Info.plist — see Docs/releasing.md ("Updating").'
    )"
    VERIFY_FIRST="$(/usr/libexec/PlistBuddy -c 'Print :SUVerifyUpdateBeforeExtraction' "$APP/Contents/Info.plist" 2>/dev/null || true)"
    [[ "$VERIFY_FIRST" == "true" ]] || fail "$(
        printf 'SUFeedURL is set and SUVerifyUpdateBeforeExtraction is not true.\n'
        printf '  Sparkle then checks an update archive against SUPublicEDKey only after\n'
        printf '  unpacking it, alongside the code signature. Set it to true in\n'
        printf '  Resources/Uttrflow-Info.plist — see Docs/releasing.md ("Updating").'
    )"
fi

# 4b. Every framework the shipped binary links is in Contents/Frameworks, and the
#     binary has an rpath that reaches it.
#
#     This check exists because its absence shipped: adding Sparkle produced an app that
#     died at launch with `Library not loaded: @rpath/Sparkle.framework/...`, and this
#     script printed its whole success summary first — signature verified, `--deep
#     --strict` passed, resources sealed. All of that was true. The app just could not
#     start. Check 4 asks the binary what resource bundles it wants; this asks it what
#     libraries it wants, which is the same question about the other half of the bundle.
LINKED_FRAMEWORKS="$(
    otool -L "$APP/Contents/MacOS/$EXECUTABLE" \
        | { grep -oE '@rpath/[A-Za-z0-9_+.-]+\.framework' || true; } \
        | sed 's|@rpath/||' | LC_ALL=C sort -u
)"
while IFS= read -r linked; do
    [[ -n "$linked" ]] || continue
    [[ -d "$APP/Contents/Frameworks/$linked" ]] || fail "$(
        printf 'the binary links %s and it is not in Contents/Frameworks.\n' "$linked"
        printf '  The app dies at launch with a dyld error, before any of its own code\n'
        printf '  runs — so nothing in it can report the problem, and every check below\n'
        printf '  this one still passes.\n'
        printf '  Built frameworks were: %s' "${FRAMEWORKS[*]:-<none>}"
    )"
done <<< "$LINKED_FRAMEWORKS"

if [[ -n "$LINKED_FRAMEWORKS" ]]; then
    otool -l "$APP/Contents/MacOS/$EXECUTABLE" \
        | grep -q 'path @executable_path/../Frameworks' || fail "$(
        printf 'the binary links a framework but has no rpath reaching Contents/Frameworks.\n'
        printf '  dyld looks where the load commands say and nowhere else.'
    )"
fi

# 4c. A distribution build must not carry the rehearsal's library-validation exception.
#     It is added to a temporary copy of the entitlements and could only reach here
#     through a mistake — which is exactly the kind of mistake that is invisible until
#     somebody reads a signature months later.
if [[ "$REAL_CERTIFICATE" == "yes" ]]; then
    codesign -d --entitlements - --xml "$APP" 2>/dev/null \
        | plutil -convert xml1 -o - - 2>/dev/null \
        | grep -q "disable-library-validation" && fail "$(
        printf 'this distribution build has library validation disabled.\n'
        printf '  That exception belongs to rehearsal builds alone. A signed app that\n'
        printf '  carries it will load any library signed by anyone, in a process that\n'
        printf '  holds microphone and Accessibility access.'
    )"
fi

# 5. The signature itself: seals intact, binary untampered, nested code valid. With
#    the resource bundles now inside Contents/Resources this passes, which is the
#    whole point of building with xcodebuild — before, the app could be self-contained
#    or verifiable, never both.
# Read once and reused by the checks below, so they cannot disagree about what was
# actually signed.
SIGNING_INFO="$(codesign -d --verbose=4 "$APP" 2>&1)" \
    || fail "$APP has no signature to inspect"

codesign --verify --deep --strict "$APP" \
    || fail "the signature on $APP does not verify"

# 6. The designated requirement really is pinned to this app. This is the check that
#    matters most and the one step 5 cannot do for it: an unpinned, cdhash-based
#    signature verifies perfectly and still loses the microphone grant on next build.
#    Ad-hoc builds are signed with the exact identifier requirement above. Developer ID
#    builds keep Apple's fuller default requirement, then prove it satisfies the expected
#    identifier and Team ID.
ACTUAL_REQUIREMENT="$(
    codesign -d -r- "$APP" 2>/dev/null \
        | sed -n 's/^#* *designated =>/designated =>/p' \
        | head -1
)"
if [[ "$REAL_CERTIFICATE" == "yes" ]]; then
    [[ -n "$ACTUAL_REQUIREMENT" ]] || fail "$(
        printf 'the distribution signature has no designated requirement.\n'
        printf '  expected it to satisfy: %s' "$REQUIREMENT"
    )"
    TEAM_ID="$(developer_id_team_id "$SIGNING_IDENTITY")"
    verify_distribution_requirement "$APP" "$ACTUAL_REQUIREMENT" "$REQUIREMENT" "$BUNDLE_ID" "$TEAM_ID" \
        || fail "$(
            printf 'designated requirement is not pinned to the bundle identifier and Team ID.\n'
            printf '  expected it to satisfy: %s\n' "$REQUIREMENT"
            printf '  actual:                 %s\n' "$ACTUAL_REQUIREMENT"
            printf '  TCC would not have a stable Developer ID identity for this app.'
        )"
else
    [[ "$ACTUAL_REQUIREMENT" == "$REQUIREMENT" ]] || fail "$(
        printf 'designated requirement is not pinned to the bundle identifier.\n'
        printf '  expected: %s\n' "$REQUIREMENT"
        printf '  actual:   %s\n' "${ACTUAL_REQUIREMENT:-<none>}"
        printf '  TCC would drop the microphone grant on the next build.'
    )"
fi

# 7. The audio-input entitlement made it into the signature, set to true. Inert today,
#    because we do not enable the hardened runtime — but the day someone does, an absent
#    or false-valued entitlement is a silent microphone denial, so it is checked now
#    while the failure is still cheap.
AUDIO_ENTITLEMENT_ERROR="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null \
    | python3 "$SCRIPT_DIR/entitlement_gate.py" require-true com.apple.security.device.audio-input 2>&1)" \
    || fail "$(
        printf '%s\n' "$AUDIO_ENTITLEMENT_ERROR"
        printf '  Under the hardened runtime this ships an app whose microphone returns\n'
        printf '  silence on any Mac that has not already granted it — with no prompt, no\n'
        printf '  error and no TCC record. Do not ship without it.'
    )"

# 8. Gates that only apply to a build meant to leave this Mac. A rehearsal build is
#    hardened but ad-hoc, so it must not be held to these.
if [[ "$REAL_CERTIFICATE" == "yes" ]]; then
    printf '%s\n' "$SIGNING_INFO" | grep -q '^Timestamp=' \
        || fail "no secure timestamp; notarisation requires one (was the network up?)"
    printf '%s\n' "$SIGNING_INFO" | grep -q 'Authority=Developer ID Application:' \
        || fail "$(
            printf 'not signed by a Developer ID Application certificate.\n'
            printf '  identity used: %s' "$SIGNING_IDENTITY"
        )"
fi

# 9. The hardened runtime is on when it was asked for, and off when it was not. A
#    distribution build that quietly lost it is one notarytool will reject; a local
#    build that quietly gained it is one whose failure mode nobody here would see.
if [[ "$HARDENED" == "yes" ]]; then
    printf '%s\n' "$SIGNING_INFO" | grep -q 'flags=.*runtime' \
        || fail "the hardened runtime was requested but is not in the signature"
else
    printf '%s\n' "$SIGNING_INFO" | grep -q 'flags=.*runtime' \
        && fail "the hardened runtime is on in a $MODE build, which did not ask for it"
fi

# 8. No path out of this machine's build tree survives in the shipped binary. A
#    `swift build` binary carries the builder's own .build directory as the fallback
#    resource-bundle location; it works on the machine that produced it and nowhere
#    else, which is the most expensive kind of bug to notice. Xcode's release accessor
#    bakes no such path, and this asserts that it stays that way.
#    As in step 4, `|| true` keeps a clean result — grep matching nothing — from
#    looking like a failed pipeline to `set -o pipefail`.
# A third-party C++ dependency (MLX) bakes its own source path via `__FILE__` into an
# assert string under the SwiftPM checkouts directory. That is a harmless debug literal,
# not a resource-bundle lookup, and it is outside our control, so paths under `checkouts/`
# are ignored; our own fallback, which is what this guards, is never under there.
LEAKED_PATHS="$(
    strings -a "$APP/Contents/MacOS/$EXECUTABLE" \
        | { grep -F "$PACKAGE_ROOT" || true; } \
        | { grep -vF "/checkouts/" || true; } \
        | LC_ALL=C sort -u \
        | head -5
)"
[[ -z "$LEAKED_PATHS" ]] || fail "$(
    printf 'the shipped binary still names this machine'"'"'s build tree:\n'
    printf '%s\n' "$LEAKED_PATHS" | sed 's/^/    /'
    printf '  A path only this Mac has cannot be a fallback anywhere else.'
)"

# 10. Nothing about the evaluation corpus is in the shipped app.
#     The corpus is roughly a thousand recordings of real people, kept in a private
#     bucket behind an operator token. None of it may be inside an app a user installs —
#     not the audio, not the bucket, not the endpoints that hand out signed URLs, and not
#     the code that knows how to ask. `UttrflowEval` is a library product, so an `import`
#     in the wrong module is all it would take, and the harness is exactly what somebody
#     reaches for when a diagnostics pane needs a word error rate.
#     Read from the artefact rather than the sources: the test suite already asserts no
#     app module imports it, and this proves the assertion was about what ships. The
#     same check refuses text and structured-data resources outside a named allow list.
#     Symbols are read from the unstripped build product the shipped binary was copied from,
#     so the strip above hides no symbol from this check.
EVAL_SYMBOLS="$(
    nm -a "$BUILT_BINARY" 2>/dev/null \
        | xcrun swift demangle 2>/dev/null \
        | { grep -oE 'UttrflowEval\.[A-Za-z_]+' || true; } \
        | LC_ALL=C sort -u | head -5
)"
[[ -z "$EVAL_SYMBOLS" ]] || fail "$(
    printf 'the evaluation harness is linked into the app:\n'
    printf '%s\n' "$EVAL_SYMBOLS" | sed 's/^/    /'
    printf '  UttrflowEval knows how to reach the corpus bucket. Nothing a user installs\n'
    printf '  may. Remove the dependency; measurement belongs in uttrflow-eval.'
)"

# The insertion fixture is a test-only window whose fields misbehave on purpose; nothing of it ships.
FIXTURE_LEAK="$(
    { find "$APP" -name 'uttrflow-insertion-fixture*'
      nm -a "$BUILT_BINARY" 2>/dev/null | { grep -F 'uttrflow_insertion_fixture' || true; }
    } | head -5
)"
[[ -z "$FIXTURE_LEAK" ]] || fail "$(
    printf 'the insertion fixture is in the bundle:\n'
    printf '%s\n' "$FIXTURE_LEAK" | sed 's/^/    /'
    printf '  It exists only for Scripts/e2e_insertion.sh. Remove the dependency on it.'
)"

STRAY_AUDIO="$(find "$APP" \( -name '*.wav' -o -name '*.aiff' -o -name '*.aif' \
    -o -name '*.m4a' -o -name '*.flac' -o -name '*.caf' \) | head -5)"
[[ -z "$STRAY_AUDIO" ]] || fail "$(
    printf 'the bundle contains audio:\n'
    printf '%s\n' "$STRAY_AUDIO" | sed 's/^/    /'
    printf '  The only sound Uttrflow ships is its recording cue, which comes from the\n'
    printf '  system. Anything else here is corpus audio that has been swept in.'
)"

# 11. The shipped binary carries no coverage instrumentation.
#     A Release build of this package came out with 6,869 profiling counters in it, nine
#     `__llvm_prf`/`__llvm_cov` sections, the profile runtime linked, and `default.profraw`
#     baked into it — so every property getter incremented a counter and the app tried to
#     write a profile on exit. It cost 5.7 MB of a 21.2 MB binary, more than a quarter of
#     what a user downloads, and nothing in Package.swift asked for any of it.
#     The build now turns it off explicitly. This proves the flag is still doing its job,
#     because a setting that silently stops applying looks exactly like one that was never
#     needed.
PROFILING="$(
    otool -l "$APP/Contents/MacOS/$EXECUTABLE" 2>/dev/null \
        | { grep -aoE '__llvm_(prf|cov)[a-z_]*' || true; } \
        | LC_ALL=C sort -u | head -5
)"
[[ -z "$PROFILING" ]] || fail "$(
    printf 'the shipped binary carries coverage instrumentation:\n'
    printf '%s\n' "$PROFILING" | sed 's/^/    /'
    printf '  Every getter increments a counter and the app writes a .profraw on exit.\n'
    printf '  The xcodebuild invocation above disables this; check that it still does.'
)"

CORPUS_STRINGS="$(
    strings -a "$APP/Contents/MacOS/$EXECUTABLE" \
        | { grep -aoE '/v1/corpus[A-Za-z0-9/_-]*|UTTRFLOW_OPERATOR_TOKEN|s3[.-][a-z0-9-]*\.amazonaws\.com' || true; } \
        | LC_ALL=C sort -u | head -5
)"
[[ -z "$CORPUS_STRINGS" ]] || fail "$(
    printf 'the shipped binary names the evaluation corpus:\n'
    printf '%s\n' "$CORPUS_STRINGS" | sed 's/^/    /'
    printf '  A bucket name or an operator endpoint in a shipped binary is a map to\n'
    printf '  private recordings, handed to everyone who downloads the app.'
)"

UNAPPROVED_TEXT_RESOURCES="$(unapproved_text_resources "$APP")"
[[ -z "$UNAPPROVED_TEXT_RESOURCES" ]] || fail "$(
    printf 'the app bundle contains unapproved text or structured-data files:\n'
    printf '%s\n' "$UNAPPROVED_TEXT_RESOURCES" | sed 's/^/    /'
    printf '  Only the explicitly named non-fixture resources in bundle.sh may ship.'
)"

# ---------------------------------------------------------------------------

# 12. The bundle and the resolved packages fit the delivery budget in Scripts/size_budget.json.
python3 Scripts/size_budget.py --app "$APP" || fail "$APP is over the size budget; Docs/performance.md#delivery-budget says how it was set"

# Basenames only; the full paths are build-tree noise nobody reading this needs.
RESOURCE_SUMMARY="no resource bundles"
if (( ${#RESOURCE_BUNDLES[@]} > 0 )); then
    RESOURCE_SUMMARY="${RESOURCE_BUNDLES[*]##*/}"
fi

cat <<EOF

Built and signed $APP

  identifier   $BUNDLE_ID
  requirement  $ACTUAL_REQUIREMENT
  signature    $SIGNATURE_SUMMARY
  resources    $RESOURCE_SUMMARY

Run it:

  open $APP

Uttrflow has no Dock tile — it is a menu-bar app — so look for the microphone in the
menu bar. macOS asks for the microphone the first time you dictate, and for
Accessibility in System Settings before it can type into another app. Both grants are
pinned to the identifier above and survive a rebuild.

The bundle is self-contained: every resource bundle its dependencies need is sealed
inside Contents/Resources, so it runs with .build deleted and on a Mac that never
built it. Gatekeeper will still refuse an ad-hoc bundle copied from another Mac;
built here, it runs.
EOF
