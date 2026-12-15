import AppKit
import SwiftUI
import Charts

/// Frame ownership stays in AppKit, as in the notch's crash-protection fix.
@MainActor
final class NotchFlowUtilityWindow {
    let window: NSWindow
    init<Content: View>(title: String, size: CGSize, resizable: Bool = true, content: Content) {
        var style: NSWindow.StyleMask = [.titled, .closable]
        if resizable { style.insert(.resizable); style.insert(.miniaturizable) }
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentMinSize = size
        let container = NSView(frame: NSRect(origin: .zero, size: size))
        let hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = []
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        window.contentView = container
        ScreenCaptureVisibilityManager.shared.register(window, scope: .panelsOnly)
    }
    func show() {
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct BatteryHistoryPopover: View {
    @State private var viewerToken = UUID()
    @State private var panelHeight: CGFloat = 660

    var body: some View {
        OrbitStatsDetailPanel(
            title: Text("Battery overview"),
            symbol: "battery.100percent",
            closeLabel: "Close battery details"
        ) {
            BatteryHistoryDashboard()
        }
        .frame(width: 560, height: panelHeight)
        .onAppear {
            let pointer = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
                panelHeight = min(660, max(340, screen.visibleFrame.height - 72))
            }
            BatteryHistoryManager.shared.setVisible(true, token: viewerToken)
        }
        .onDisappear {
            BatteryHistoryManager.shared.setVisible(false, token: viewerToken)
        }
    }
}

private struct BatteryHistoryDashboard: View {
    @ObservedObject private var battery = BatteryHistoryManager.shared
    @State private var hours = 6

    private var chargeState: LocalizedStringKey {
        guard BatteryHistoryManager.batterySupported else { return "This Mac has no built-in battery" }
        guard let status = battery.status else { return "Battery status unavailable" }
        if status.isCharging { return "Charging" }
        return status.isPluggedIn ? "Connected to power" : "Running on battery"
    }

    private var timeDomain: ClosedRange<Date> {
        BatteryHistoryManager.timeDomain(hours: hours, now: Date())
    }

    private func readings(in domain: ClosedRange<Date>) -> [BatteryHistorySample] {
        let recent = BatteryHistoryManager.samples(battery.samples, in: domain)
        let step = max(1, recent.count / 480)
        return recent.enumerated().filter { $0.offset.isMultiple(of: step) || $0.offset == recent.count - 1 }.map(\.element)
    }

    var body: some View {
        let domain = timeDomain
        let samples = readings(in: domain)
        chargeSnapshot
        chargeHistory(samples, domain: domain)
        batteryHealth
        powerHistory(samples, domain: domain)
        diagnostics
        if let error = battery.storageError {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.red)
                .accessibilityElement(children: .combine)
        }
    }

    private var chargeSnapshot: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Current charge")
                    .font(OrbitNotchPalette.label)
                    .foregroundStyle(OrbitNotchPalette.quietInk)
                Text(battery.status?.percentage.map { "\($0)%" } ?? "—")
                    .font(.system(size: 34, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(.green)
            }
            Spacer(minLength: 4)
            Label(chargeState, systemImage: battery.status?.isPluggedIn == true ? "powerplug" : "battery.100percent")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(battery.status?.isCharging == true ? Color.mint : OrbitNotchPalette.ink)
        }
        .padding(12)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func chargeHistory(_ samples: [BatteryHistorySample], domain: ClosedRange<Date>) -> some View {
        OrbitStatsDetailSection(title: String(localized: "Charge history")) {
            Picker("History range", selection: $hours) {
                Text("6 hours").tag(6)
                Text("24 hours").tag(24)
                Text("7 days").tag(168)
                Text("30 days").tag(720)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if samples.count < 2 {
                historyMessage(
                    BatteryHistoryManager.batterySupported ? "History is starting" : "No built-in battery",
                    explanation: BatteryHistoryManager.batterySupported
                        ? "A sample is saved each minute while your Mac is awake. The graph will grow as you use it."
                        : "Battery history is available on Macs with an internal battery."
                )
                .frame(minHeight: 106)
            } else {
                Chart(samples) { sample in
                    LineMark(x: .value("Time", sample.date), y: .value("Charge", sample.level))
                        .foregroundStyle(.green)
                        .interpolationMethod(.linear)
                    if sample.charging {
                        PointMark(x: .value("Time", sample.date), y: .value("Charge", sample.level))
                            .foregroundStyle(.mint)
                            .symbolSize(10)
                    }
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: 0...100)
                .chartYAxisLabel("Charge (%)")
                .chartPlotStyle { $0.background(.black.opacity(0.25)) }
                .frame(height: 140)
                .accessibilityLabel("Battery charge history")
                caption("Mint dots mark charging. Sleep periods have no readings.")
            }
        }
    }

    private var batteryHealth: some View {
        let maximumCapacity = battery.health?.maximumCapacityPercent
        let health = maximumCapacity ?? battery.diagnostics.calculatedHealthPercent
        return OrbitStatsDetailSection(title: String(localized: "Battery health")) {
            HStack(alignment: .top, spacing: 16) {
                readout(maximumCapacity == nil ? "Estimated health" : "Maximum capacity",
                        health.map { "\($0)%" } ?? unavailable, symbol: "heart.fill", tint: .pink)
                readout("Condition", battery.health?.condition ?? unavailable,
                        symbol: "checkmark.shield", tint: .mint)
                readout("Cycles", battery.diagnostics.cycleCount.map(String.init) ?? unavailable,
                        symbol: "arrow.triangle.2.circlepath", tint: .purple)
            }
        }
    }

    private func powerHistory(_ samples: [BatteryHistorySample], domain: ClosedRange<Date>) -> some View {
        OrbitStatsDetailSection(title: String(localized: "Battery power")) {
            if samples.contains(where: { $0.watts != nil }) {
                Chart(samples) { sample in
                    if let watts = sample.watts {
                        LineMark(x: .value("Time", sample.date), y: .value("Battery power", watts))
                            .foregroundStyle(.orange)
                            .interpolationMethod(.linear)
                    }
                }
                .chartXScale(domain: domain)
                .chartYAxisLabel("Watts")
                .chartPlotStyle { $0.background(.black.opacity(0.25)) }
                .frame(height: 104)
                .accessibilityLabel("Battery power history")
            } else {
                historyMessage("No power samples yet", explanation: "Battery power appears here when macOS reports it.")
            }
            caption("Positive watts enter the battery. Negative watts leave it. This chart shows battery power only.")
        }
    }

    private var diagnostics: some View {
        OrbitStatsDetailSection(title: String(localized: "Battery diagnostics")) {
            HStack(alignment: .top, spacing: 16) {
                readout("Voltage", number(battery.diagnostics.voltageVolts, suffix: "V"), symbol: "bolt", tint: .blue)
                readout("Current", number(battery.diagnostics.currentAmps, suffix: "A"), symbol: "waveform.path", tint: .orange)
                readout("Adapter", battery.diagnostics.adapterWatts.map { "\($0) W" } ?? String(localized: "Not connected"),
                        symbol: "powerplug", tint: .cyan)
            }
            HStack(alignment: .top, spacing: 16) {
                readout("Full capacity", battery.diagnostics.fullChargeCapacityMAh.map { "\($0) mAh" } ?? unavailable,
                        symbol: "battery.100percent", tint: .green)
                readout("Design capacity", battery.diagnostics.designCapacityMAh.map { "\($0) mAh" } ?? unavailable,
                        symbol: "battery.100percent", tint: OrbitNotchPalette.quietInk)
                readout("Temperature", temperatureReading, symbol: "thermometer.medium", tint: .orange)
            }
            caption("History stays on this Mac and is retained for 30 days.")
        }
    }

    private func readout(_ label: LocalizedStringKey, _ value: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol).foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(label)
            }
            .font(OrbitNotchPalette.caption)
            .foregroundStyle(OrbitNotchPalette.quietInk)
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func historyMessage(_ title: LocalizedStringKey, explanation: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "chart.xyaxis.line")
                .foregroundStyle(OrbitNotchPalette.signal)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(OrbitNotchPalette.label)
                caption(explanation)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func caption(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(OrbitNotchPalette.quietInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var unavailable: String { String(localized: "Unavailable") }

    private var temperatureReading: String {
        guard let temperature = battery.diagnostics.temperatureCelsius else { return unavailable }
        let reading = Measurement(value: temperature, unit: UnitTemperature.celsius)
        return reading.formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                             numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    private func number(_ value: Double?, suffix: String) -> String {
        value.map { String(format: "%.2f %@", $0, suffix) } ?? unavailable
    }
}
