<p align="center"><img src=".github/assets/orbit-icon.png" width="120" alt="Orbit icon"></p>
<h1 align="center">Orbit for macOS</h1>

[![Orbit CI](https://github.com/BlueyTKH/Orbit/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/BlueyTKH/Orbit/actions/workflows/ci.yml)

Orbit puts music, your schedule and live controls in the Mac notch. On displays without a camera cutout, including Sidecar, the same controls open from a small pill in the menu bar.

**Free preview 3.1.0 · Build 1763** · [What changed](RELEASE_NOTES.md) · [Build from source](#build) · [Privacy](PRIVACY.md)

Requires an Apple silicon Mac and macOS 14.6 or later. The bundled Now Playing adapter requires macOS 15 or later. [Download the free preview](https://github.com/BlueyTKH/Orbit/releases/tag/v3.1.0-preview.1) or build from source. The preview is ad-hoc signed and has not been notarized by Apple. Read the [installation guidance](RELEASE_NOTES.md#installing-the-preview) first. There is no countdown or payment in this build.

## Around the notch

- **Home** pairs playback with Calendar. Start a timer or stopwatch to use the Calendar space for the running clock. Pause or finish it to bring Calendar back.
- **Timer** includes a countdown, stopwatch and alarm. Alarms wait until your Mac is awake. Choose whether starting a clock returns you to Home in Settings → Timer.
- **Live activities** show weather reports, morning summaries, recording status, AirPods connections and listening modes.
- **Batteries** tracks Mac power, connected accessories and individual AirPods. Choose rings, lists or bars for desktop widgets and customise their colours.
- **Workspace tools** include Shelf, clipboard history, notes, window snapping, break reminders and system stats.

## Device setup

Open **Settings → Batteries & Widgets**. Enable nearby Bluetooth discovery and choose **Track battery** for the devices you want. Orbit scans briefly once a minute, connects only to selected devices, reads the standard Battery Service when exposed, then disconnects. macOS may request Bluetooth permission or pairing. iPhone/iPad support depends on what the device and OS expose; discovery alone does not guarantee a battery reading. Bluetooth reads do not report charging state.

The optional trusted-device reader uses macOS’s MobileDevice framework. It reads already-trusted iPhones/iPads over USB or a reachable Wi-Fi sync connection; it never pairs a device or changes sync settings. This route may require connecting once, unlocking and approving Trust, then enabling Wi-Fi visibility in Finder. Detailed phone health and Apple Watch battery are not included.

Add desktop/Notification Center widgets through **Edit Widgets → Orbit Batteries**. Right-click a widget → **Edit Widget** for style, colour and device choices. Custom colours follow displayed positions; explicitly select devices to keep their order stable. Empty device selection means Automatic. Widgets follow macOS’s refresh scheduling; they are not one-second live displays. Missing/stale readings remain unavailable and show their update age.

## Updating from NotchFlow

Orbit keeps the established bundle identity and keychain service identifiers. Existing preferences and sign-ins remain in their original internal domains. On first Release launch, saved files move from the `NotchFlow` folders in Application Support, Documents and Caches into `Orbit`. Conflicting files are preserved in a recovery folder; battery histories are merged by timestamp. Development builds use separate storage and do not migrate Release data.

The installed application is **Orbit.app**. Legacy internal type/module identifiers remain for compatibility; these are not additional apps.

## Build

Open **Orbit.xcodeproj**, scheme **Orbit**. The main Swift module remains `NotchFlow` for compatibility with existing tests. A recent Xcode supporting the project’s SDK APIs is required; main-app macOS deployment target is 14.6. Widget sizes/features vary by macOS version.

```sh
xcodebuild -project Orbit.xcodeproj -scheme Orbit -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Unsigned compilation does not provision runnable widgets. For your own signed build, set your development team and matching team-prefixed app group in the main app/widget entitlements and `OrbitShared/OrbitBatterySnapshot.swift`. Use the separate development entitlements for Debug. Never commit signing keys or service credentials.

The local signing script requires a certificate identity argument and preserves the app’s existing permissions. General-download signing/notarization must be completed before presenting a binary as a notarized public installer. Source availability and the in-app Public release label do not imply notarization.

For distribution outside the App Store, `scripts/package_apple_silicon_release.sh` signs the app and disk image with a Developer ID Application identity, submits the image using a Keychain notarization profile, and verifies the stapled ticket.

### In-app updates

Orbit uses [Sparkle](https://sparkle-project.org/documentation/). To enable it in a distribution build, set the Xcode build settings `ORBIT_UPDATE_FEED_URL` to the HTTPS appcast URL and `ORBIT_UPDATE_PUBLIC_KEY` to the EdDSA public key printed by Sparkle's `generate_keys`. Keep the private key in the release signing Keychain. With either setting missing, **Check for Updates…** is disabled.

For each release, increase the build number, sign and notarize the app and DMG, then use Sparkle's [publishing tools](https://sparkle-project.org/documentation/publishing/) to sign the final DMG and generate the appcast. Upload the DMG before updating the feed. Sparkle can prompt users to opt in to automatic checks. Installation is user initiated.

## Measurement limits

Adapter capacity is separate from measured charging input. Input cadence depends on macOS telemetry; battery draw prefers instantaneous current when available. App energy is partial main-process CPU attribution and excludes display/GPU/helpers. Native Mac/AirPods alert dismissal is a conservative Accessibility-based trial, may depend on alert layout/language and requires real-alert verification. No new temperature or charge-control helper is included.

## Privacy and attribution

See [Privacy](PRIVACY.md), [GPL licence](LICENSE), [Notice](NOTICE), [Assets copyright](COPYRIGHT_ASSETS) and [Trademarks](TRADEMARKS). The notice includes upstream project credits and third-party licences. AirPods 4 artwork is credited to Falah3D under CC BY 4.0 in NOTICE. The new Orbit icon is original vector artwork. Juicy informed battery UX research; its source and artwork are not bundled.

Private settings, battery history, diagnostic snapshots, signing credentials and local build caches are excluded from the public source export.
