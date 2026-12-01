#!/bin/bash
set -euo pipefail

# Package an Apple silicon Release build, then submit the final disk image to Apple.
app=${1:?Usage: package_apple_silicon_release.sh Apple-silicon-app Developer-ID-identity notarization-profile output-dmg}
identity=${2:?Developer ID Application signing identity required}
profile=${3:?Keychain notarization profile required}
output=${4:?Output DMG path required}
root=$(cd "$(dirname "$0")/.." && pwd)
id_report=$(/usr/bin/security find-identity -v -p codesigning)
if ! grep -F -- "$identity" <<<"$id_report" | grep -q '"Developer ID Application:'; then
    echo 'The specified Developer ID Application signing identity is unavailable.' >&2
    exit 1
fi
[[ ! -e "$output" ]]
[[ "$(lipo -archs "$app/Contents/MacOS/Orbit")" == arm64 ]]
xcrun notarytool history --keychain-profile "$profile" >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/image"
bundle="$work/image/Orbit.app"
ditto "$app" "$bundle"
find "$bundle/Contents/PlugIns" -maxdepth 1 -name '*.xctest' -type d -exec rm -rf {} +
for executable in "$bundle/Contents/MacOS/NotchFlowLowPowerHelper" \
    "$bundle/Contents/Helpers/NowPlayingTestClient" \
    "$bundle/Contents/PlugIns/OrbitWidgets.appex/Contents/MacOS/OrbitWidgets"; do
    [[ "$(lipo -archs "$executable")" == arm64 ]]
done
for component in "$bundle/Contents/MacOS/NotchFlowLowPowerHelper" \
    "$bundle/Contents/Helpers/NowPlayingTestClient" \
    "$bundle/Contents/Frameworks/Lottie.framework" \
    "$bundle/Contents/Resources/MediaRemoteAdapter.framework"; do
    codesign --force --sign "$identity" --options runtime --timestamp "$component"
done
codesign --force --sign "$identity" --options runtime --timestamp \
    --entitlements "$root/OrbitWidgets/OrbitWidgets.entitlements" "$bundle/Contents/PlugIns/OrbitWidgets.appex"
codesign --force --sign "$identity" --options runtime --timestamp \
    --entitlements "$root/DynamicIsland/DynamicIsland.entitlements" "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"
ln -s /Applications "$work/image/Applications"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$bundle/Contents/Info.plist")
hdiutil create -quiet -srcfolder "$work/image" -volname "Orbit $version for Apple silicon" -format UDZO "$work/Orbit-Apple-Silicon.dmg"
codesign --force --sign "$identity" --timestamp "$work/Orbit-Apple-Silicon.dmg"
if ! xcrun notarytool submit "$work/Orbit-Apple-Silicon.dmg" --keychain-profile "$profile" --wait --output-format json > "$work/notarization.json"; then
    cat "$work/notarization.json" >&2
    exit 1
fi
cat "$work/notarization.json"
python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1]))["status"] != "Accepted")' "$work/notarization.json"
xcrun stapler staple "$work/Orbit-Apple-Silicon.dmg"
xcrun stapler validate "$work/Orbit-Apple-Silicon.dmg"
hdiutil verify "$work/Orbit-Apple-Silicon.dmg"
spctl --assess --type open --context context:primary-signature --verbose=2 "$work/Orbit-Apple-Silicon.dmg"
mv -n "$work/Orbit-Apple-Silicon.dmg" "$output"
shasum -a 256 "$output"
