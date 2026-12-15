import SwiftUI
import Defaults
import WidgetKit

struct OrbitWidgetsSettings: View {
    @ObservedObject private var nearby = NearbyBatteryManager.shared
    @Default(.orbitNearbyBatteriesEnabled) private var nearbyEnabled
    @ObservedObject private var hub = OrbitBatteryHub.shared
    @Default(.orbitTrustedDevicesEnabled) private var trustedDevices
    @Default(.orbitCombineDuplicateDevices) private var combineDuplicates
    @State private var previewStyle: OrbitWidgetStyle = .rings
    @State private var previewColours: OrbitWidgetColourMode = .devices
    @State private var previewAccent: OrbitWidgetAccent = .blue
    @State private var previewMonochrome = false
    var body: some View {
        Form {
            Section("Every battery, one place") {
                Picker("Preview style", selection: $previewStyle) {
                    ForEach([OrbitWidgetStyle.rings, .list, .bars], id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }.pickerStyle(.segmented)
                Picker("Preview colours", selection: $previewColours) {
                    Text("Device colours").tag(OrbitWidgetColourMode.devices)
                    Text("Muted device colours").tag(OrbitWidgetColourMode.muted)
                    Text("Saved device colours").tag(OrbitWidgetColourMode.savedDevices)
                    Text("Battery status").tag(OrbitWidgetColourMode.status)
                    Text("Single accent").tag(OrbitWidgetColourMode.accent)
                }
                if previewColours == .accent {
                    Picker("Preview accent", selection: $previewAccent) {
                        ForEach([OrbitWidgetAccent.blue, .lavender, .mint, .peach, .pink, .teal, .green, .graphite], id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }
                }
                Toggle("Preview monochrome", isOn: $previewMonochrome)
                preview.frame(maxWidth: .infinity).padding(.vertical, 8)
                Text("This uses the same layout and colours as the medium desktop widget. Preview choices do not change your desktop widgets; edit each widget to configure it.").font(.caption).foregroundStyle(.secondary)
                Text("Small, medium, large and extra-large widgets. Each widget has its own style, colour and device selection. Edit Widget offers battery-status colours, device colours, a single accent, custom colours by device position, and monochrome. Choose Saved device colours to use the colours assigned below, even when Automatic ordering changes. Custom by position retains the existing slot colours.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Add an Orbit widget") {
                Label("Right-click the desktop and choose Edit Widgets, or open Notification Center → Edit Widgets.", systemImage: "1.circle.fill")
                Label("Search Orbit Batteries and choose a size.", systemImage: "2.circle.fill")
                Label("Right-click the widget → Edit Widget. Choose rings, list or bars, and select devices in your preferred order.", systemImage: "3.circle.fill")
                Text("Leave Devices empty for Automatic: the lowest available battery appears first. Widget updates are scheduled by macOS; the menu bar refreshes more often.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Connection guide") {
                Label("Bluetooth discovery does not guarantee a battery reading. Track only the devices you want below.", systemImage: "antenna.radiowaves.left.and.right")
                Label("For iPhone or iPad, connect and trust by USB first. Wi-Fi reading also requires Finder Wi-Fi visibility.", systemImage: "cable.connector")
                Label("Readings older than three minutes are marked unavailable. Widgets refresh when macOS permits.", systemImage: "clock")
            }
            Section("Nearby Bluetooth batteries") {
                Toggle("Discover nearby battery devices", isOn: $nearbyEnabled)
                Text("No cable required for devices exposing the Bluetooth Battery Service. Choose which devices to track below. iPhone/iPad availability depends on Bluetooth pairing and what the device exposes; proximity alone does not guarantee a reading.")
                    .font(.caption).foregroundStyle(.secondary)
                Text(nearby.status).font(.caption).foregroundStyle(.secondary)
                if nearbyEnabled {
                    Button("Scan now") { nearby.scan() }
                    ForEach(nearby.candidates) { candidate in
                        HStack {
                            Text(candidate.name); Spacer()
                            Button(nearby.tracks(candidate.id) ? "Stop tracking" : "Track battery") {
                                nearby.track(candidate.id, enabled: !nearby.tracks(candidate.id))
                            }
                        }
                    }
                }
            }
            Section("Optional USB / Wi-Fi reader") {
                Toggle("Read already-trusted iPhone and iPad batteries", isOn: $trustedDevices)
                Text("Connect by cable, unlock the device and approve Trust in Finder/on the device. To connect later over Wi-Fi, enable Show this device when on Wi-Fi in Finder. Orbit never pairs a device or changes its settings for you.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("This optional reader connects only to already-trusted devices made reachable by macOS. Nearby Bluetooth discovery is configured separately above. No extra iPhone app or cloud account is used.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Device readings") {
                Toggle("Combine matching phone and tablet names", isOn: $combineDuplicates)
                Text("Keeps a personally named phone/tablet in one row across discovery paths. Disable this if distinct devices share the same name. AirPods sides and generic device names stay separate.")
                    .font(.caption).foregroundStyle(.secondary)
                if hub.devices.isEmpty { Text("Waiting for a reported battery reading…").foregroundStyle(.secondary) }
                ForEach(hub.devices) { device in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(device.name, systemImage: device.widgetSymbol)
                            Spacer()
                            Text(device.usableLevel(at: Date()).map { "\($0)%" + (device.charging ? " · Charging" : "") }
                                ?? (device.connected ? "Reading unavailable" : "Offline")).foregroundStyle(.secondary)
                            Text(device.observedAt, style: .relative).font(.caption).foregroundStyle(.secondary)
                        }
                        HStack {
                            Text("Widget colour").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Picker(device.name + " colour", selection: Binding(
                                get: { device.widgetAccent ?? "" },
                                set: { hub.setWidgetAccent($0, for: device.id) }
                            )) {
                                Text("Automatic").tag("")
                                ForEach(OrbitWidgetAccent.allCases, id: \.rawValue) { accent in
                                    Text(accent.rawValue.capitalized).tag(accent.rawValue)
                                }
                            }
                            .labelsHidden()
                            .accessibilityLabel(device.name + " colour")
                            .frame(width: 150)
                        }
                    }.padding(.vertical, 4)
                }
                Text("Choose Saved device colours in Edit Widget to use these assignments. Muted device colours offers softer accents on the neutral widget background.").font(.caption).foregroundStyle(.secondary)
                Button("Reset device colours") {
                    for device in hub.devices { hub.setWidgetAccent("", for: device.id) }
                }
                Button("Refresh readings") { hub.refresh() }
                if let error = hub.storageError { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }.navigationTitle("Batteries & Widgets").onAppear { hub.start(); hub.refresh() }
    }
    private var preview: some View {
        let configuration = OrbitBatteryConfiguration()
        configuration.style = previewStyle
        configuration.colourMode = previewColours
        configuration.accent = previewAccent
        configuration.monochrome = previewMonochrome
        let now = Date()
        let entry = OrbitBatteryEntry(date: now, configuration: configuration,
            snapshot: OrbitBatterySnapshot(writtenAt: now, devices: hub.devices))
        return OrbitBatteryWidgetView(entry: entry, familyOverride: .systemMedium)
            .padding(16).frame(width: 360, height: 190)
            .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 18))
    }
}
