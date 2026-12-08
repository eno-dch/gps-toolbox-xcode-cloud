#!/bin/bash
set -euo pipefail

usage() {
    printf '%s\n' 'Usage: Scripts/build-ipa.sh TEAM_ID [BUNDLE_ID] [OUTPUT_DIRECTORY]' >&2
    exit 2
}

[[ $# -ge 1 && $# -le 3 ]] || usage
team_id=$1
bundle_id=${2:-app.gpstoolbox.native}
[[ $team_id =~ ^[A-Z0-9]{10}$ && $bundle_id =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || usage
if ! command -v xcodebuild >/dev/null || ! xcrun --sdk iphoneos --show-sdk-version | awk -F. '$1 >= 27 { ok=1 } END { exit !ok }'; then
    printf '%s\n' 'Xcode with the iOS 27 or newer SDK is required.' >&2
    exit 1
fi

root=$(cd "$(dirname "$0")/.." && pwd)
output=${3:-"$root/build/$(date +%Y%m%d-%H%M%S)"}
mkdir -p "$output"
output=$(cd "$output" && pwd)
if [[ -e "$output/GPSToolbox.xcarchive" || -e "$output/IPA" ]]; then
    printf '%s\n' 'Choose an output directory without a prior archive or IPA export.' >&2
    exit 2
fi
export_options=$(mktemp)
trap 'rm -f "$export_options"' EXIT

cat > "$export_options" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>debugging</string>
    <key>destination</key><string>export</string>
    <key>signingStyle</key><string>automatic</string>
    <key>teamID</key><string>$team_id</string>
</dict>
</plist>
PLIST

xcodebuild archive \
    -project "$root/GPSToolbox.xcodeproj" -scheme GPSToolbox \
    -configuration Release -destination 'generic/platform=iOS' \
    -archivePath "$output/GPSToolbox.xcarchive" -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$team_id" TOOLBOX_BUNDLE_ID="$bundle_id"

xcodebuild -exportArchive -archivePath "$output/GPSToolbox.xcarchive" \
    -exportOptionsPlist "$export_options" -exportPath "$output/IPA" -allowProvisioningUpdates

shopt -s nullglob
packages=("$output"/IPA/*.ipa)
if [[ ${#packages[@]} -eq 0 ]]; then
    printf '%s\n' 'The export did not produce an IPA.' >&2
    exit 1
fi
printf '%s\n' "${packages[@]}"
