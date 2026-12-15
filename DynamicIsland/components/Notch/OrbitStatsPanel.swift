import SwiftUI
import Charts
import Defaults

enum OrbitStatsMetric: String, CaseIterable, Hashable, Defaults.Serializable {
    case cpu, memory, gpu, battery, network, disk

    var title: String {
        switch self {
        case .cpu: String(localized: "CPU")
        case .memory: String(localized: "Memory")
        case .gpu: String(localized: "GPU")
        case .battery: String(localized: "Battery")
        case .network: String(localized: "Network")
        case .disk: String(localized: "Disk")
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .gpu: "display"
        case .battery: "battery.100percent"
        case .network: "network"
        case .disk: "internaldrive"
        }
    }

    var isRate: Bool { self == .network || self == .disk }

    var directions: (first: String, second: String) {
        self == .network
            ? (String(localized: "Download"), String(localized: "Upload"))
            : (String(localized: "Read"), String(localized: "Write"))
    }
}

struct OrbitStatsReading: Identifiable {
    struct Point {
        let position: Double
        let value: Double
    }

    struct Series {
        let label: String
        let points: [Point]

        init(label: String, points: [Point]) {
            self.label = label
            self.points = points.filter { $0.position.isFinite && $0.value.isFinite }
        }

        init(label: String, history: [Double]) {
            self.init(label: label, points: history.enumerated().map { index, value in
                Point(position: history.count == 1 ? 1 : Double(index) / Double(max(1, history.count - 1)), value: value)
            })
        }
    }

    let metric: OrbitStatsMetric
    let value: String
    var secondary: String? = nil
    let series: [Series]
    var id: OrbitStatsMetric { metric }

    static func percent(_ metric: OrbitStatsMetric, _ value: String, _ history: [Double]) -> Self {
        Self(metric: metric, value: value, series: [.init(label: metric.title, history: history)])
    }

    static func paired(_ metric: OrbitStatsMetric, primary: String, secondary: String,
                       first: [Double], second: [Double]) -> Self {
        Self(metric: metric, value: primary, secondary: secondary, series: [
            .init(label: metric.directions.first, history: first),
            .init(label: metric.directions.second, history: second)
        ])
    }

    var ceiling: Double {
        metric.isRate ? max(0.001, series.flatMap(\.points).map(\.value).max() ?? 0) : 100
    }

    var spokenValue: String {
        guard let secondary else { return value }
        return "\(metric.directions.first) \(value), \(metric.directions.second) \(secondary)"
    }
}

/// One active timeline next to a live ledger. Each ledger row keeps the
/// original details action independently of the selected chart.
struct OrbitStatsPanel<Details: View>: View {
    let readings: [OrbitStatsReading]
    @Binding var selected: OrbitStatsMetric
    @Binding var details: OrbitStatsMetric?
    @Binding var hoveredMetric: OrbitStatsMetric?
    @ViewBuilder var detailContent: (OrbitStatsReading) -> Details
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var active: OrbitStatsReading? {
        readings.first { $0.metric == selected } ?? readings.first
    }

    var body: some View {
        if let active {
            HStack(spacing: 14) {
                timeline(for: active)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Divider().overlay(OrbitNotchPalette.rule)
                VStack(spacing: 0) {
                    ForEach(readings) { reading in
                        ledgerRow(reading)
                            .transition(.opacity)
                        if reading.id != readings.last?.id {
                            Rectangle().fill(OrbitNotchPalette.rule).frame(height: 1)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .frame(minWidth: 130, idealWidth: 158, maxWidth: 180)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .foregroundStyle(OrbitNotchPalette.ink)
        }
    }

    private func timeline(for reading: OrbitStatsReading) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(reading.metric.isRate ? reading.metric.directions.first : reading.metric.title)
                    .font(OrbitNotchPalette.label)
                    .foregroundStyle(OrbitNotchPalette.quietInk)
                    .lineLimit(1)
                Spacer(minLength: 3)
                if readings.count > 1 {
                    Picker("Timeline metric", selection: Binding(
                        get: { reading.metric }, set: { selected = $0 }
                    )) {
                        ForEach(readings) { item in Text(item.metric.title).tag(item.metric) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .accessibilityLabel("Timeline metric")
                }
            }
            Text(reading.value)
                .font(.system(size: 25, weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .layoutPriority(1)
            if let value = reading.secondary {
                Text("\(reading.metric.directions.second) \(value)")
                    .font(OrbitNotchPalette.caption)
                    .foregroundStyle(OrbitNotchPalette.violet)
                    .lineLimit(1)
            }

            ZStack(alignment: .leading) {
                if reading.series.allSatisfy({ $0.points.isEmpty }) {
                    Text("No history yet")
                        .font(OrbitNotchPalette.caption)
                        .foregroundStyle(OrbitNotchPalette.quietInk)
                } else {
                    OrbitStatsTimeline(reading: reading)
                        .id(reading.metric)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 31, maxHeight: .infinity, alignment: .leading)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: reading.metric)

            HStack {
                Text(reading.metric == .battery ? "6 hours ago" : "Earlier")
                Spacer()
                Text("Now")
            }
            .font(OrbitNotchPalette.caption)
            .foregroundStyle(OrbitNotchPalette.quietInk)
            .accessibilityHidden(true)
        }
    }

    private func ledgerValue(_ reading: OrbitStatsReading) -> String {
        switch reading.metric {
        case .disk: String(localized: "R ") + reading.value
        case .network: "↓ \(reading.value)"
        default: reading.value
        }
    }

    private func ledgerRow(_ reading: OrbitStatsReading) -> some View {
        Button {
            details = reading.metric
        } label: {
            HStack(spacing: 6) {
                Image(systemName: reading.metric.symbol)
                    .frame(width: 14)
                    .foregroundStyle(OrbitNotchPalette.signal)
                    .accessibilityHidden(true)
                Text(reading.metric.title).font(OrbitNotchPalette.label)
                Spacer(minLength: 3)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(ledgerValue(reading))
                    if let secondary = reading.secondary {
                        Text(reading.metric == .disk ? String(localized: "W ") + secondary : "↑ \(secondary)")
                            .foregroundStyle(OrbitNotchPalette.quietInk)
                    }
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(OrbitNotchPalette.quietInk)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 22, maxHeight: .infinity)
            .padding(.horizontal, 3)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(hoveredMetric == reading.metric ? OrbitNotchPalette.well : .clear)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hoveredMetric == reading.metric)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(reading.metric == .battery ? Text("Open battery history and health") : Text("Open process details"))
        .onHover { hovering in
            if hovering {
                hoveredMetric = reading.metric
            } else if hoveredMetric == reading.metric {
                hoveredMetric = nil
            }
        }
        .accessibilityLabel(reading.metric.title)
        .accessibilityValue(reading.spokenValue)
        .accessibilityHint(reading.metric == .battery ? Text("Opens battery history and health") : Text("Opens process details"))
        .popover(isPresented: Binding(
            get: { details == reading.metric },
            set: { if !$0 && details == reading.metric { details = nil } }
        )) { detailContent(reading) }
    }
}

struct OrbitStatsTimeline: View {
    let reading: OrbitStatsReading

    var body: some View {
        Chart {
            ForEach(reading.series.indices, id: \.self) { index in
                let series = reading.series[index]
                let color = index == 0 ? OrbitNotchPalette.signal : OrbitNotchPalette.violet
                ForEach(series.points.indices, id: \.self) { pointIndex in
                    let point = series.points[pointIndex]
                    if series.points.count == 1 {
                        PointMark(x: .value("Timeline", point.position), y: .value(series.label, point.value))
                            .foregroundStyle(color)
                    } else {
                        LineMark(x: .value("Timeline", point.position), y: .value(series.label, point.value),
                                 series: .value("Metric", series.label))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 1.7, lineCap: .round, dash: index == 0 ? [] : [3, 3]))
                    }
                }
            }
        }
        .chartXScale(domain: 0.0...1.0)
        .chartYScale(domain: 0...reading.ceiling)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(values: [0, reading.ceiling / 2, reading.ceiling]) { _ in
                AxisGridLine().foregroundStyle(OrbitNotchPalette.rule)
            }
        }
        .chartPlotStyle { plot in
            plot.orbitPanel(radius: 6)
        }
        .accessibilityLabel("\(reading.metric.title) timeline")
        .accessibilityHint(reading.metric == .battery ? Text("Charge over the last six hours") : Text("Recent performance samples"))
    }
}

struct OrbitStatsEmptyState: View {
    let enabled: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform.path")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(OrbitNotchPalette.signal)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(enabled ? "No metrics selected" : "Stats is off").font(.headline)
                Text(enabled ? "Choose metrics in Settings → Stats." : "Enable Stats monitoring in Settings to see performance.")
                    .font(.caption)
                    .foregroundStyle(OrbitNotchPalette.quietInk)
            }
        }
        .foregroundStyle(OrbitNotchPalette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(12)
    }
}
