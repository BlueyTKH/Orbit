#!/bin/bash
set -euo pipefail

# Certificate-backed identity is mandatory; never silently fall back to ad-hoc.
APP_PATH=${1:?Usage: sign_local_release.sh app-path signing-identity}
SIGNING_IDENTITY=${2:?A certificate-backed signing identity is required}
[[ "$SIGNING_IDENTITY" != "-" ]] || { echo 'Ad-hoc release signing is not supported.' >&2; exit 1; }
case "${3:-local}" in
    local) timestamp_option=--timestamp=none; signing_options=("$timestamp_option") ;;
    distribution) timestamp_option=--timestamp; signing_options=(--options runtime "$timestamp_option") ;;
    *) echo 'Signing mode must be local or distribution.' >&2; exit 1 ;;
esac
SCRIPT_ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENTITLEMENTS_PATH="$SCRIPT_ROOT/DynamicIsland/DynamicIsland.entitlements"
[[ -d "$APP_PATH/Contents" ]] || exit 1
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP_PATH/Contents/Info.plist")" == 'com.kayhsen.NotchFlow' ]] || exit 1

for nested in \
    "$APP_PATH/Contents/MacOS/NotchFlowLowPowerHelper" \
    "$APP_PATH/Contents/Frameworks/Lottie.framework" \
    "$APP_PATH/Contents/Resources/MediaRemoteAdapter.framework" \
    "$APP_PATH/Contents/Helpers/NowPlayingTestClient"; do
    /usr/bin/codesign --force --sign "$SIGNING_IDENTITY" "${signing_options[@]}" "$nested"
done

sparkle="$APP_PATH/Contents/Frameworks/Sparkle.framework"
if [[ -d "$sparkle" ]]; then
    for nested in "$sparkle/Versions/Current/Autoupdate" \
        "$sparkle/Versions/Current/Updater.app" \
        "$sparkle/Versions/Current/XPCServices/"*.xpc \
        "$sparkle"; do
        /usr/bin/codesign --force --sign "$SIGNING_IDENTITY" --options runtime "$timestamp_option" \
            --preserve-metadata=identifier,entitlements "$nested"
    done
fi

if [[ -d "$APP_PATH/Contents/PlugIns/OrbitWidgets.appex" ]]; then
    /usr/bin/codesign --force --sign "$SIGNING_IDENTITY" "${signing_options[@]}" --entitlements "$SCRIPT_ROOT/OrbitWidgets/OrbitWidgets.entitlements" "$APP_PATH/Contents/PlugIns/OrbitWidgets.appex"
fi
/usr/bin/codesign --force --sign "$SIGNING_IDENTITY" "${signing_options[@]}" --entitlements "$ENTITLEMENTS_PATH" "$APP_PATH"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$APP_PATH"
FINAL_ENTITLEMENTS_PATH=$(mktemp /private/tmp/notchflow-entitlements.XXXXXX)
trap 'rm -f "$FINAL_ENTITLEMENTS_PATH"' EXIT
/usr/bin/codesign -d --entitlements :- "$APP_PATH" > "$FINAL_ENTITLEMENTS_PATH"
for required in com.apple.security.device.camera com.apple.security.automation.apple-events; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print :$required" "$FINAL_ENTITLEMENTS_PATH")" == true ]] || exit 1
done
/usr/bin/codesign -d -r- "$APP_PATH"
