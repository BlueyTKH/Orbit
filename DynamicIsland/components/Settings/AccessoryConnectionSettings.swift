import SwiftUI
import Defaults

struct AccessoryConnectionSettings: View {
    @Default(.showBluetoothDeviceConnections) private var showConnections
    @Default(.showAirPodsDisconnections) private var showDisconnections
    @Default(.airPodsConnectionStyle) private var connectionStyle
    @Default(.airPodsDisconnectionStyle) private var disconnectionStyle
    @Default(.airPodsConnectionDuration) private var airPodsDuration
    @Default(.showMouseConnections) private var showMouse
    @Default(.mouseConnectionStyle) private var mouseStyle
    @Default(.mouseConnectionDuration) private var mouseDuration
    @ObservedObject private var manager = AccessoryConnectionManager.shared
    var body: some View {
        Section {
            previewRow("Connection appearance", selection: $connectionStyle, kind: .airPods, connected: true)
                .disabled(!showConnections)
            Toggle("Show AirPods disconnections", isOn: $showDisconnections).disabled(!showConnections)
            previewRow("Disconnection appearance", selection: $disconnectionStyle, kind: .airPods, connected: false)
                .disabled(!showConnections || !showDisconnections)
            Stepper("Display for \(airPodsDuration) seconds", value: $airPodsDuration, in: 1...60).disabled(!showConnections)
        } header: { Text("AirPods Connection Alerts") } footer: {
            Text("Small shows the left and right charge separately beside the camera. Expanded adds your device name and connection status. Disconnections show the last reported levels. Listening-mode controls keep their existing appearance.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Section {
            Toggle("Show mouse connections", isOn: $showMouse)
            previewRow("Connection appearance", selection: $mouseStyle, kind: .mouse, connected: true)
                .disabled(!showMouse)
            Stepper("Display for \(mouseDuration) seconds", value: $mouseDuration, in: 1...60).disabled(!showMouse)
            ForEach(manager.connectedMice, id: \.address) { mouse in
                LabeledContent(mouse.name, value: mouse.main.map { "\($0)%" } ?? "Battery unavailable")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } header: { Text("Mouse Connection Alerts") } footer: {
            Text("Shows the battery charge reported by macOS when a Bluetooth mouse connects. The circular indicator and percentage-text switches above also apply here. Unknown readings stay unavailable.")
                .font(.caption).foregroundStyle(.secondary)
        }.onAppear { manager.start() }
    }
    private func previewRow(_ title: String, selection: Binding<BatteryNotificationStyle>,
                            kind: AccessoryKind, connected: Bool) -> some View {
        HStack {
            Picker(title, selection: selection) {
                Text("Small").tag(BatteryNotificationStyle.compact)
                Text("Expanded").tag(BatteryNotificationStyle.standard)
            }.pickerStyle(.menu)
            Menu {
                Button("Small") { manager.preview(kind: kind, connected: connected, style: .compact) }
                Button("Expanded") { manager.preview(kind: kind, connected: connected, style: .standard) }
            } label: {
                Label("Preview", systemImage: "eye")
            } primaryAction: {
                manager.preview(kind: kind, connected: connected, style: selection.wrappedValue)
            }
            .fixedSize()
            .accessibilityLabel(kind == .mouse ? "Preview mouse connection" :
                connected ? "Preview AirPods connection" : "Preview AirPods disconnection")
        }
    }
}
