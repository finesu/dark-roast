#!/bin/bash
# The steps of a release, in the order .github/workflows/release.yml runs them. It ends with a draft release:
# nothing here publishes, and nothing makes a tag.
#
#   tools/release.sh <step>
#
# Never add `set -x`: it would print the secrets.
set -euo pipefail
cd "$(dirname "$0")/.."

name="Dark Roast"
repo=${GITHUB_REPOSITORY:-finesu/dark-roast}
work=${RELEASE_DIR:-$PWD/build/release}
derived=${DERIVED_DATA:-$PWD/build}
archive=$work/DarkRoast.xcarchive
app="$work/export/$name.app"
keychain=$work/signing.keychain-db
identity="Developer ID Application"

die() { echo "error: $*" >&2; exit 1; }
info() { plutil -extract "$1" raw -o - "$app/Contents/Info.plist"; }
# No spaces in the file name: GitHub would change them, and the address in the feed would be wrong.
dmg() { echo "$work/updates/Dark-Roast-$(info CFBundleShortVersionString).dmg"; }

# Refuses a version that is already out, or a build number that Sparkle wouldn't take for an update.
guard() {
    local settings version build releases tags feed last
    settings=$(xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -configuration Release \
        -destination 'generic/platform=macOS' -derivedDataPath "$derived" -showBuildSettings -json) \
        || die "can't read the build settings"
    settings=$(jq -e '.[] | select(.target == "DarkRoast").buildSettings' <<<"$settings")
    version=$(jq -er '.MARKETING_VERSION' <<<"$settings")
    build=$(jq -er '.CURRENT_PROJECT_VERSION' <<<"$settings")
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "MARKETING_VERSION '$version' isn't like 1.2.3"
    [[ $build =~ ^[1-9][0-9]*$ ]] || die "CURRENT_PROJECT_VERSION '$build' isn't a whole number"

    releases=$(gh api --paginate --slurp "repos/$repo/releases?per_page=100") || die "can't read the releases"
    jq -e --arg tag "v$version" 'any(add[]; .tag_name == $tag and (.draft | not)) | not' <<<"$releases" >/dev/null \
        || die "v$version is already published"
    # A release would be made from an old tag's commit, not from the one that was built.
    tags=$(gh api "repos/$repo/git/matching-refs/tags/v$version" --jq '.[].ref') || die "can't read the tags"
    if grep -qxF "refs/tags/v$version" <<<"$tags"; then die "the tag v$version already exists"; fi

    if jq -e 'any(add[]; (.draft or .prerelease) | not)' <<<"$releases" >/dev/null; then
        feed=$(gh release download --repo "$repo" --pattern appcast.xml --output -) \
            || die "can't read appcast.xml of the latest release"
        [[ $(xmllint --xpath "count(//*[local-name()='version'])" - <<<"$feed") == 1 ]] \
            || die "the latest appcast.xml doesn't have exactly one sparkle:version"
        last=$(xmllint --xpath "string(//*[local-name()='version'])" - <<<"$feed")
        [[ $last =~ ^[0-9]+$ ]] || die "sparkle:version '$last' isn't a whole number"
        (( build > last )) || die "CURRENT_PROJECT_VERSION is $build, but $last is already published"
        echo "v$version ($build) is newer than the published build $last"
    else
        echo "v$version ($build) is the first release"
    fi
}

# Needs DEVELOPER_ID_P12 and DEVELOPER_ID_P12_PASSWORD.
import_certificate() {
    # It changes the list of keychains, so not on somebody's own Mac.
    [[ ${GITHUB_ACTIONS:-} == true ]] || die "only for GitHub Actions"
    local password team p12=$work/certificate.p12
    mkdir -p "$work"
    trap 'rm -f "$work/certificate.p12"' EXIT
    (umask 077; base64 --decode <<<"$DEVELOPER_ID_P12" >"$p12") || die "DEVELOPER_ID_P12 isn't base64"
    password=$(openssl rand -hex 24)
    security create-keychain -p "$password" "$keychain"
    security set-keychain-settings -lut 7200 "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    security import "$p12" -k "$keychain" -f pkcs12 -P "$DEVELOPER_ID_P12_PASSWORD" -T /usr/bin/codesign >/dev/null
    # Without this codesign asks in a window, and nobody is there to answer.
    security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null
    security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
    team=$(team) || die "no '$identity' certificate in DEVELOPER_ID_P12"
    echo "::add-mask::$team"
    # Only identities whose chain leads to Apple are listed as valid.
    [[ $(security find-identity -v -p codesigning "$keychain" | grep -c "\"$identity: ") == 1 ]] \
        || die "no single valid '$identity' identity. Is the Developer ID intermediate certificate missing?"
    echo "The certificate is ready"
}

delete_keychain() {
    if [[ -e $keychain ]]; then security delete-keychain "$keychain"; fi
}

# The team id comes from the certificate, because it must not be in git.
team() {
    security find-certificate -c "$identity" -p "$keychain" | team_of_certificate
}
team_of_certificate() {
    openssl x509 -noout -subject -nameopt multiline | sed -n 's/^ *organizationalUnitName *= *//p' | grep -E '^[A-Z0-9]{10}$'
}

# The hardened runtime is turned on here and not in the project. With it, a Release build made on a Mac without
# the certificate would quit at launch: an ad hoc signature has no team, so macOS won't let the app load Sparkle.
build_archive() {
    local team signing=()
    if [[ -e $keychain ]]; then
        team=$(team)
        signing=("CODE_SIGN_IDENTITY=$identity" "DEVELOPMENT_TEAM=$team" "OTHER_CODE_SIGN_FLAGS=--timestamp")
    fi
    xcodebuild -project DarkRoast.xcodeproj -scheme DarkRoast -configuration Release \
        -destination 'generic/platform=macOS' -derivedDataPath "$derived" -archivePath "$archive" \
        ENABLE_HARDENED_RUNTIME=YES CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO ${signing[@]+"${signing[@]}"} archive
}

# Signs the app and everything inside Sparkle.framework again, each with its own entitlements.
export_app() {
    local options=$work/ExportOptions.plist
    plutil -create xml1 "$options"
    plutil -insert method -string developer-id "$options"
    plutil -insert signingStyle -string manual "$options"
    plutil -insert signingCertificate -string "$identity" "$options"
    plutil -insert teamID -string "$(team)" "$options"
    xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -exportPath "$work/export"
    check_signatures "$(team)"
}

# Notarization would refuse these too, but only after minutes, and without saying which build setting is wrong.
check_signatures() {
    local team=$1 file arch text count=0
    codesign --verify --deep --strict "$app"
    while IFS= read -r -d '' file; do
        [[ $(file -b "$file") == *Mach-O* ]] || continue
        for arch in $(lipo -archs "$file"); do
            text=$(codesign -d -a "$arch" -vv --entitlements - "$file" 2>&1)
            grep -q "^Authority=$identity: " <<<"$text" || die "$file ($arch): not signed with $identity"
            grep -qx "TeamIdentifier=$team" <<<"$text" || die "$file ($arch): another team"
            grep -q "^CodeDirectory .*flags=.*runtime" <<<"$text" || die "$file ($arch): no hardened runtime"
            grep -q "^Timestamp=" <<<"$text" || die "$file ($arch): no secure timestamp"
            if grep -q "get-task-allow" <<<"$text"; then die "$file ($arch): has get-task-allow"; fi
            count=$((count + 1))
        done
    done < <(find "$app" -type f -print0)
    (( count > 0 )) || die "no programs in $app"
    echo "$count signatures are fine"
}

# Needs NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER_ID.
notarize() {
    local file=$1 key=$work/notary.p8 result=$work/notary.json id
    local account=(--key "$key" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")
    trap 'rm -f "$work/notary.p8"' EXIT
    (umask 077; printf '%s\n' "$NOTARY_KEY" >"$key")
    xcrun notarytool submit "$file" "${account[@]}" --wait --timeout 40m --output-format json >"$result" || true
    cat "$result"; echo
    if [[ $(jq -r '.status' "$result") != Accepted ]]; then
        id=$(jq -r '.id // empty' "$result")
        if [[ -n $id ]]; then xcrun notarytool log "$id" "${account[@]}" || true; fi
        die "Apple didn't notarize $(basename "$file")"
    fi
}

notarize_app() {
    ditto -c -k --keepParent "$app" "$work/app.zip"
    notarize "$work/app.zip"
    # The ticket goes into the app itself, so it opens without the internet too.
    xcrun stapler staple "$app"
}

# How the window looks comes from two files in git, so nothing here needs Finder. tools/make_dmg_layout.py makes DS_Store.
make_dmg() {
    local stage=$work/dmg look=tools/dmg
    [[ -s $look/DS_Store && -s $look/background.tiff ]] || die "$look doesn't have DS_Store and background.tiff"
    mkdir -p "$stage" "$work/updates"
    ditto "$app" "$stage/$name.app"
    # -n: on a second run it would follow the first link and write into the real /Applications.
    ln -sfn /Applications "$stage/Applications"
    cp "$look/background.tiff" "$stage/.background.tiff"
    cp "$look/DS_Store" "$stage/.DS_Store"
    # ULFO is lzfse. macOS 14 opens it, and APFS too.
    hdiutil create -volname "$name" -srcfolder "$stage" -fs APFS -format ULFO "$(dmg)"
    check_dmg
}

# Looks into the finished image: a DMG without its window would still pass every other check.
check_dmg() {
    local mount=$work/mounted
    mkdir -p "$mount"
    hdiutil attach "$(dmg)" -readonly -nobrowse -noautoopen -mountpoint "$mount" >/dev/null
    trap 'hdiutil detach "$work/mounted" -force >/dev/null' EXIT
    cmp "$mount/.DS_Store" tools/dmg/DS_Store || die "the DMG doesn't have the window's layout"
    cmp "$mount/.background.tiff" tools/dmg/background.tiff || die "the DMG doesn't have the window's background"
    [[ $(readlink "$mount/Applications") == /Applications ]] || die "the DMG has no link to Applications"
    [[ $(diskutil info -plist "$mount" | plutil -extract VolumeName raw -o - -) == "$name" ]] \
        || die "the volume isn't called $name, so Finder wouldn't find the background"
    codesign --verify --deep --strict "$mount/$name.app"
    echo "The DMG has its window"
}

sign_dmg() { codesign --sign "$identity" --timestamp "$(dmg)"; }

notarize_dmg() {
    notarize "$(dmg)"
    xcrun stapler staple "$(dmg)"
}

# What Gatekeeper says on a user's Mac.
verify() {
    codesign --verify --deep --strict "$app"
    codesign --verify --strict "$(dmg)"
    xcrun stapler validate "$app"
    xcrun stapler validate "$(dmg)"
    assess --type execute "$app"
    assess --type open --context context:primary-signature "$(dmg)"
}

# With Gatekeeper off spctl accepts anything, so its exit code alone proves nothing.
assess() {
    local text
    text=$(spctl --assess -vv "$@" 2>&1) || die "Gatekeeper refuses it: $text"
    echo "$text"
    grep -qx "source=Notarized Developer ID" <<<"$text" || die "Gatekeeper doesn't see it as notarized"
}

# Needs SPARKLE_PRIVATE_KEY. After the DMG is stapled: stapling changes the file, and so its signature and length.
make_appcast() {
    local url
    url="https://github.com/$repo/releases/download/v$(info CFBundleShortVersionString)/"
    # printf is part of bash, so the key is in no list of processes.
    printf '%s\n' "$SPARKLE_PRIVATE_KEY" | "$derived/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast" \
        --ed-key-file - --download-url-prefix "$url" --maximum-deltas 0 \
        -o "$work/updates/appcast.xml" "$work/updates"
    # With a wrong key generate_appcast only warns.
    xcrun swift tools/check_appcast.swift "$work/updates/appcast.xml" "$(dmg)" "$app" "$url$(basename "$(dmg)")"
}

# No unit test notices a Release build with updates off, so this starts the app and waits for its first check.
# Before the first release GitHub answers 404. That's fine: what counts is that the app asked.
start_check() {
    local pid started answer="" seconds=${START_CHECK_SECONDS:-60}
    # Every copy with the real id shares the user's own settings.
    [[ ${GITHUB_ACTIONS:-} == true || $(info CFBundleIdentifier) != io.github.finesu.dark-roast ]] \
        || die "on your own Mac use a copy with its own bundle id"
    if pgrep -x "$name" >/dev/null; then die "$name is already running"; fi
    # Sparkle checks once a day, so after an earlier check it would rightly stay silent.
    if defaults read "$(info CFBundleIdentifier)" SULastCheckTime >/dev/null 2>&1; then
        die "a copy with this bundle id has already checked for updates on this Mac"
    fi
    started=$(date '+%Y-%m-%d %H:%M:%S')
    "$app/Contents/MacOS/$name" &
    pid=$!
    trap "kill $pid 2>/dev/null || true" EXIT
    while [[ -z $answer ]] && (( SECONDS < seconds )); do
        sleep 2
        kill -0 "$pid" 2>/dev/null || die "the app quit by itself"
        # Nothing in the app but Sparkle uses the network, so any answer is an answer to the update check.
        answer=$(/usr/bin/log show --start "$started" --style compact --predicate \
            "processID == $pid AND subsystem == 'com.apple.CFNetwork' AND eventMessage CONTAINS 'received response, status'" \
            | grep 'received response' || true)
    done
    [[ -n $answer ]] || die "the app didn't ask for updates in $seconds seconds"
    echo "$answer"
    sleep 5
    kill -0 "$pid" 2>/dev/null || die "the app quit by itself after the update check"
    echo "The app runs and asks for updates"
}

# Needs GH_TOKEN and GITHUB_SHA. Fills the draft of this version, or makes it. Never touches a published release.
# Uploads can stop halfway, so the title warns until both files are there. Running it again repairs the draft.
draft() {
    local version tag found warning feed=$work/updates/appcast.xml expected actual
    version=$(info CFBundleShortVersionString)
    tag=v$version
    warning="NOT READY, don't publish: $name $version"
    found=$(gh api --paginate --slurp "repos/$repo/releases?per_page=100" \
        | jq -r --arg tag "$tag" 'add[] | select(.tag_name == $tag) | if .draft then "draft" else "published" end')
    case $found in
        "") gh release create "$tag" --repo "$repo" --draft --title "$warning" --notes "" ;;
        draft) gh release edit "$tag" --repo "$repo" --title "$warning" ;;
        published) die "$tag is already published" ;;
        *) die "there is more than one release for $tag" ;;
    esac
    gh release upload "$tag" --repo "$repo" --clobber "$(dmg)" "$feed"
    expected=$(printf '%s %s uploaded\n' "$(basename "$(dmg)")" "$(stat -f %z "$(dmg)")" appcast.xml "$(stat -f %z "$feed")" | sort)
    actual=$(gh release view "$tag" --repo "$repo" --json assets --jq '.assets[] | "\(.name) \(.size) \(.state)"' | sort)
    [[ $actual == "$expected" ]] || die "the draft has other files than expected:"$'\n'"$actual"
    # GitHub may refuse the commit when it changes a workflow. The files are already there then, only the title warns.
    gh release edit "$tag" --repo "$repo" --target "$GITHUB_SHA" --title "$name $version"
    echo "The draft of $tag is ready"
}

case ${1:-} in
    guard|import_certificate|build_archive|export_app|notarize_app|make_dmg|sign_dmg|notarize_dmg|verify|make_appcast|start_check|draft|delete_keychain) "$1" ;;
    *) die "unknown step '${1:-}'" ;;
esac
