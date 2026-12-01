#!/bin/bash
set -euo pipefail
bundle=${1:?Pass the built Orbit.app path}
for executable in 'Contents/MacOS/Orbit' \
    'Contents/MacOS/NotchFlowLowPowerHelper' \
    'Contents/Helpers/NowPlayingTestClient' \
    'Contents/PlugIns/OrbitWidgets.appex/Contents/MacOS/OrbitWidgets'; do
    architectures=$(lipo -archs "$bundle/$executable")
    if [[ "$architectures" != arm64 ]]; then
        printf '%s: expected arm64, found %s\n' "$executable" "$architectures" >&2
        exit 1
    fi
    printf '%s: %s\n' "$executable" "$architectures"
done
