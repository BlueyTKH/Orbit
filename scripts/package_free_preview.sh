#!/bin/bash
# Explicit ad-hoc public preview only. The notarized distribution path is separate.
set -euo pipefail
input=${1:?Pass the unsigned Orbit Release app}
output=${2:?Pass a new DMG output path}
root=$(cd "$(dirname "$0")/.." && pwd)
[[ ! -e "$output" && "$output" == *.dmg ]]
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/image"
app="$work/image/Orbit.app"
ditto "$input" "$app"
info="$app/Contents/Info.plist"
python3 - "$info" <<'PY'
import sys,plistlib
p=plistlib.load(open(sys.argv[1],'rb'))
assert p['CFBundleIdentifier']=='com.kayhsen.NotchFlow'
assert 'OrbitPrivateLifetime' not in p
assert not any(p.get(k) for k in ['OrbitLicenseKey','OrbitCheckout','SUFeedURL','SUPublicEDKey'])
PY
[[ -z "$(find "$app" \( -name '*.xctest' -o -name '*.provisionprofile' -o -name '*.p12' -o -name '*.pem' -o -name '*.debug.dylib' \) -print -quit)" ]]
bash "$root/scripts/qa/check_apple_silicon_bundle.sh" "$app"
sign_preview() { /usr/bin/codesign --force --sign - --timestamp=none "$@"; }
for nested in "$app/Contents/MacOS/NotchFlowLowPowerHelper" "$app/Contents/Helpers/NowPlayingTestClient" "$app/Contents/Resources/MediaRemoteAdapter.framework" "$app/Contents/Frameworks/Lottie.framework"; do
    sign_preview "$nested"
done
sparkle="$app/Contents/Frameworks/Sparkle.framework"
for nested in "$sparkle/Versions/Current/Autoupdate" "$sparkle/Versions/Current/Updater.app" "$sparkle/Versions/Current/XPCServices/"*.xpc "$sparkle"; do
    sign_preview --preserve-metadata=identifier,entitlements "$nested"
done
sign_preview --entitlements "$root/OrbitWidgets/OrbitWidgets.entitlements" "$app/Contents/PlugIns/OrbitWidgets.appex"
sign_preview --entitlements "$root/DynamicIsland/DynamicIsland.entitlements" "$app"
codesign --verify --deep --strict "$app"
codesign -dv "$app" 2>&1 | grep 'Signature=adhoc'
ln -s /Applications "$work/image/Applications"
cat > "$work/image/Read Me.txt" <<'END'
Orbit for Apple silicon • Free preview

Drag Orbit to Applications. This build is ad-hoc signed. Apple has not
verified the developer or notarized this app. Review the GitHub release
and compare the DMG checksum before opening. Only if you trust this copy,
try opening Orbit once, then use System Settings > Privacy & Security >
Open Anyway if macOS offers it for an unidentified developer.
Stop if you see a malware, damaged app or tampering alert.

No trial countdown or charge. Please keep a backup of any earlier install.
END
hdiutil create -quiet -srcfolder "$work/image" -volname "Orbit Free Preview" -format UDZO "$output"
hdiutil verify "$output"
shasum -a 256 "$output"
