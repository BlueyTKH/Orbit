/*
 * NotchFlow (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import Defaults
import SwiftUI

struct OrbitStatsDetailSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Rectangle().fill(OrbitNotchPalette.rule).frame(height: 1)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(OrbitNotchPalette.signal)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CPUUsageDashboard: View {
    let breakdown: CPULoadBreakdown
    let loadAverage: LoadAverage
    let uptime: TimeInterval
    let coreCount: Int
    let systemColor: Color
    let userColor: Color
    let idleColor: Color
    let temperature: CPUTemperatureMetrics
    let frequency: CPUFrequencyMetrics?

    @Default(.cpuTemperatureUnit) private var temperatureUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    DetailRow(color: systemColor, label: String(localized: "System"), value: StatsFormatting.percentage(breakdown.system))
                    DetailRow(color: userColor, label: String(localized: "User"), value: StatsFormatting.percentage(breakdown.user))
                    DetailRow(color: idleColor, label: String(localized: "Idle"), value: StatsFormatting.percentage(breakdown.idle))
                }

                VStack(alignment: .leading, spacing: 8) {
                    DetailRow(color: OrbitNotchPalette.amber, label: String(localized: "Temperature"), value: temperatureText)
                    DetailRow(color: userColor, label: String(localized: "Frequency"), value: frequencyText)
                    DetailRow(color: nil, label: String(localized: "Logical cores"), value: "\(max(coreCount, 1))")
                }
            }

            DetailRow(color: nil, label: String(localized: "Uptime"), value: StatsFormatting.abbreviatedDuration(uptime))
            if let frequency, frequency.eCoreGHz != nil || frequency.pCoreGHz != nil {
                HStack(spacing: 18) {
                    if let efficiency = frequency.eCoreGHz {
                        DetailRow(color: nil, label: "E", value: formatGHz(efficiency))
                    }
                    if let performance = frequency.pCoreGHz {
                        DetailRow(color: nil, label: "P", value: formatGHz(performance))
                    }
                }
            }
            LoadAverageRow(loadAverage: loadAverage)
        }
    }

    private var temperatureText: String {
        guard let celsius = temperature.celsius else { return "—" }
        let value = temperatureUnit == .celsius ? celsius : celsius * 9 / 5 + 32
        return String(format: "%.0f%@", value, temperatureUnit.symbol)
    }

    private var frequencyText: String {
        frequency.map { formatGHz($0.overallGHz) } ?? "—"
    }

    private func formatGHz(_ value: Double) -> String {
        String(format: "%.1f GHz", value)
    }
}

struct RingArc: View {
    let start: Double
    let end: Double
    let color: Color
    var lineWidth: CGFloat = 14
    
    var body: some View {
        Circle()
            .trim(from: CGFloat(start), to: CGFloat(end))
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}

struct LegendRow: View {
    let color: Color
    let title: String
    let value: String
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
        }
    }
}

struct LoadAverageRow: View {
    let loadAverage: LoadAverage
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Load Average")
                .font(.caption)
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                LoadAverageValue(label: String(localized: "1m"), value: loadAverage.oneMinute)
                LoadAverageValue(label: String(localized: "5m"), value: loadAverage.fiveMinutes)
                LoadAverageValue(label: String(localized: "15m"), value: loadAverage.fifteenMinutes)
            }
        }
    }
}

struct LoadAverageValue: View {
    let label: String
    let value: Double
    
    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(String(format: "%.2f", value))
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
        }
    }
}

struct DetailRow: View {
    let color: Color?
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            if let color {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
                .lineLimit(1)
                .layoutPriority(0.5)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
        }
    }
}

struct CPUCoreUsageGrid: View {
    let cores: [CPUCoreUsage]
    let accentColor: Color

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 90), spacing: 14, alignment: .top)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(cores) { core in
                CPUCoreUsageCell(core: core, accentColor: accentColor)
            }
        }
    }
}

private struct CPUCoreUsageCell: View {
    let core: CPUCoreUsage
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Core \(core.id + 1)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text(StatsFormatting.percentage(core.usage))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(accentColor)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                let progress = max(0, min(core.usage / 100, 1))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(accentColor)
                        .frame(width: width * progress)
                }
            }
            .frame(height: 8)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.black.opacity(0.18))
        )
    }
}

struct CPUDetailsGrid: View {
    let breakdown: CPULoadBreakdown
    let loadAverage: LoadAverage
    let uptime: TimeInterval
    let coreCount: Int
    let systemColor: Color
    let userColor: Color
    var showLoadAverage: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Usage Breakdown")
                    .font(.caption)
                    .foregroundColor(.secondary)
                DetailRow(color: nil, label: String(localized: "Total"), value: StatsFormatting.percentage(breakdown.activeUsage))
                DetailRow(color: systemColor, label: String(localized: "System"), value: StatsFormatting.percentage(breakdown.system))
                DetailRow(color: userColor, label: String(localized: "User"), value: StatsFormatting.percentage(breakdown.user))
                DetailRow(color: Color.gray.opacity(0.4), label: String(localized: "Idle"), value: StatsFormatting.percentage(breakdown.idle))
            }

            Divider().padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 8) {
                Text("System")
                    .font(.caption)
                    .foregroundColor(.secondary)
                DetailRow(color: nil, label: String(localized: "Logical cores"), value: "\(max(coreCount, 1))")
                DetailRow(color: nil, label: String(localized: "Uptime"), value: StatsFormatting.abbreviatedDuration(uptime))
            }

            if showLoadAverage {
                Divider().padding(.vertical, 4)
                LoadAverageRow(loadAverage: loadAverage)
            }
        }
    }
}


struct CPUProcessList: View {
    let processes: [ProcessStats]
    let accentColor: Color
    var displayLimit: Int? = nil
    
    private var visibleProcesses: [ProcessStats] {
        if let limit = displayLimit {
            return Array(processes.prefix(limit))
        }
        return processes
    }
    
    var body: some View {
        VStack(spacing: 8) {
            if visibleProcesses.isEmpty {
                Text("No process data yet. Keep stats open for a moment.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(Array(visibleProcesses.enumerated()), id: \.element.pid) { index, process in
                    CPUProcessRow(process: process, rank: index + 1, accentColor: accentColor)
                    if process.id != visibleProcesses.last?.id {
                        Divider().padding(.leading, 32)
                    }
                }
            }
        }
    }
}

struct CPUProcessRow: View {
    let process: ProcessStats
    let rank: Int
    let accentColor: Color
    
    var body: some View {
        HStack(spacing: 9) {
            Text(rank, format: .number)
                .font(OrbitNotchPalette.caption.monospacedDigit())
                .foregroundStyle(OrbitNotchPalette.quietInk)
                .frame(width: 18, alignment: .trailing)
            iconView
                .accessibilityHidden(true)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                )
            
            VStack(alignment: .leading, spacing: 2) {
                Text(process.name)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(process.memoryUsageString)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text(process.cpuUsageString)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(accentColor)
        }
        .accessibilityElement(children: .combine)
    }

    private var iconView: some View {
        Group {
            if let icon = process.icon {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
            } else {
                ZStack {
                    accentColor.opacity(0.15)
                    Image(systemName: "app")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(accentColor)
                }
            }
        }
    }
}
