#!/bin/bash
set -euo pipefail

if [[ ${GITHUB_ACTIONS:-} != true || $(uname -s) != Darwin ]]; then
    printf '%s\n' 'Run this script on the GitHub-hosted macOS signing runner.' >&2
    exit 2
fi

for setting in IOS_DISTRIBUTION_P12 IOS_DISTRIBUTION_P12_PASSWORD IOS_APP_PROFILE IOS_WIDGET_PROFILE IOS_TEAM_ID IOS_BUNDLE_ID; do
    if [[ -z ${!setting:-} ]]; then
        printf 'Missing GitHub Actions secret or variable: %s\n' "$setting" >&2
        exit 2
    fi
done
if [[ ! $IOS_TEAM_ID =~ ^[A-Z0-9]{10}$ || ! $IOS_BUNDLE_ID =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; then
    printf '%s\n' 'Invalid Apple Team ID or application bundle identifier.' >&2
    exit 2
fi

umask 077
temp=$(mktemp -d "${RUNNER_TEMP:-/tmp}/gpstoolbox-signing.XXXXXXXX")
keychain="$temp/ios-signing.keychain-db"
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
installed_profiles=()
cleanup() {
    security delete-keychain "$keychain" >/dev/null 2>&1 || true
    for profile in "${installed_profiles[@]:-}"; do
        if [[ -n "$profile" ]]; then rm -f "$profile"; fi
    done
    rm -rf "$temp"
}
trap cleanup EXIT

decode_profile() {
    local input=$1
    local bundle=$2
    local source="$temp/$bundle.mobileprovision"
    local plist="$temp/$bundle.plist"
    local team_id app_id profile_id

    printf '%s' "$input" | base64 -D > "$source"
    security cms -D -i "$source" -o "$plist"
    team_id=$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$plist")
    app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$plist")
    profile_id=$(/usr/libexec/PlistBuddy -c 'Print :UUID' "$plist")
    if [[ $team_id != "$IOS_TEAM_ID" || $app_id != *."$bundle" || ! $profile_id =~ ^[0-9A-Fa-f-]{36}$ ]] ||
       ! /usr/libexec/PlistBuddy -c 'Print :ProvisionedDevices:0' "$plist" >/dev/null 2>&1 ||
       [[ $(/usr/libexec/PlistBuddy -c 'Print :Entitlements:get-task-allow' "$plist") != false ]]; then
        printf 'Expected an Ad Hoc profile for %s with at least one registered device.\n' "$bundle" >&2
        exit 2
    fi

    cp "$source" "$profiles/$profile_id.mobileprovision"
    installed_profiles+=("$profiles/$profile_id.mobileprovision")
}

extension_id="$IOS_BUNDLE_ID.LiveActivity"
mkdir -p "$profiles" build/ci
decode_profile "$IOS_APP_PROFILE" "$IOS_BUNDLE_ID"
decode_profile "$IOS_WIDGET_PROFILE" "$extension_id"

export APP_PROFILE_NAME WIDGET_PROFILE_NAME
APP_PROFILE_NAME=$(/usr/libexec/PlistBuddy -c 'Print :Name' "$temp/$IOS_BUNDLE_ID.plist")
WIDGET_PROFILE_NAME=$(/usr/libexec/PlistBuddy -c 'Print :Name' "$temp/$extension_id.plist")

printf '%s' "$IOS_DISTRIBUTION_P12" | base64 -D > "$temp/distribution.p12"
keychain_password=$(openssl rand -hex 24)
security create-keychain -p "$keychain_password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$keychain_password" "$keychain"
security import "$temp/distribution.p12" -k "$keychain" -P "$IOS_DISTRIBUTION_P12_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"

python3 - "$temp/ExportOptions.plist" <<'PY'
import os
import plistlib
import sys

bundle_id = os.environ["IOS_BUNDLE_ID"]
with open(sys.argv[1], "wb") as file:
    plistlib.dump({
        "method": "release-testing",
        "destination": "export",
        "signingStyle": "manual",
        "signingCertificate": "Apple Distribution",
        "teamID": os.environ["IOS_TEAM_ID"],
        "provisioningProfiles": {
            bundle_id: os.environ["APP_PROFILE_NAME"],
            bundle_id + ".LiveActivity": os.environ["WIDGET_PROFILE_NAME"],
        },
    }, file)
PY

xcodebuild archive -project GPSToolbox.xcodeproj -scheme GPSToolbox \
    -configuration Release -destination 'generic/platform=iOS' \
    -archivePath "$temp/GPSToolbox.xcarchive" \
    CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Distribution" \
    "DEVELOPMENT_TEAM=$IOS_TEAM_ID" "TOOLBOX_BUNDLE_ID=$IOS_BUNDLE_ID" \
    "TOOLBOX_APP_PROFILE=$APP_PROFILE_NAME" "TOOLBOX_WIDGET_PROFILE=$WIDGET_PROFILE_NAME"

xcodebuild -exportArchive -archivePath "$temp/GPSToolbox.xcarchive" \
    -exportOptionsPlist "$temp/ExportOptions.plist" -exportPath build/ci/IPA

shopt -s nullglob
packages=(build/ci/IPA/*.ipa)
if [[ ${#packages[@]} -ne 1 ]]; then
    printf '%s\n' 'Expected exactly one signed IPA.' >&2
    exit 1
fi
unzip -q "${packages[0]}" -d "$temp/ipa"
apps=("$temp"/ipa/Payload/*.app)
if [[ ${#apps[@]} -ne 1 || ! -f "${apps[0]}/embedded.mobileprovision" ||
      ! -f "${apps[0]}/PlugIns/TripLiveActivity.appex/embedded.mobileprovision" ]]; then
    printf '%s\n' 'The IPA is missing the signed app or Live Activity extension.' >&2
    exit 1
fi
codesign --verify --deep --strict "${apps[0]}"
printf 'Verified signed IPA: %s\n' "${packages[0]}"
