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

import SwiftUI

struct MemoryStatsDetailView: View {
    @ObservedObject private var statsManager = StatsManager.shared
    @State private var topProcesses: [ProcessStats] = []

    private let accentColor = OrbitNotchPalette.signal
    private let processDisplayLimit = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            OrbitStatsDetailSection(title: String(localized: "Memory Overview")) {
                MemoryUsageDashboard(breakdown: statsManager.memoryBreakdown, accentColor: accentColor)
            }

            OrbitStatsDetailSection(title: String(localized: "Top Processes")) {
                CPUProcessList(processes: topProcesses, accentColor: accentColor, displayLimit: processDisplayLimit)
            }

            OrbitStatsDetailSection(title: String(localized: "Pressure & Swap")) {
                MemoryHealthView(breakdown: statsManager.memoryBreakdown, accentColor: accentColor)
            }
        }
        .onAppear(perform: refreshProcesses)
        .onReceive(statsManager.$lastUpdated) { _ in
            refreshProcesses()
        }
    }

    private func refreshProcesses() {
        let processes = statsManager.getProcessesRankedByMemory()
        topProcesses = Array(processes.prefix(processDisplayLimit))
    }
}

private struct MemoryUsageDashboard: View {
    let breakdown: MemoryBreakdown
    let accentColor: Color

    private let freeColor = Color.gray.opacity(0.28)

    var body: some View {
        let totalsSection = VStack(alignment: .leading, spacing: 12) {
            DetailRow(color: accentColor.opacity(0.8), label: String(localized: "Used"), value: formattedBytes(breakdown.usedBytes))
            DetailRow(color: freeColor.opacity(0.9), label: String(localized: "Free"), value: formattedBytes(breakdown.freeBytes))
            DetailRow(color: nil, label: String(localized: "Total"), value: formattedBytes(breakdown.totalBytes))
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        let breakdownSection = VStack(alignment: .leading, spacing: 8) {
            Text("Breakdown")
                .font(.caption)
                .foregroundColor(.secondary)
            MemoryBreakdownRow(label: String(localized: "App"), value: breakdown.appBytes, total: breakdown.totalBytes, color: accentColor.opacity(0.85))
            MemoryBreakdownRow(label: String(localized: "Cached"), value: breakdown.cacheBytes, total: breakdown.totalBytes, color: accentColor.opacity(0.65))
            MemoryBreakdownRow(label: String(localized: "Wired"), value: breakdown.wiredBytes, total: breakdown.totalBytes, color: accentColor.opacity(0.45))
            MemoryBreakdownRow(label: String(localized: "Compressed"), value: breakdown.compressedBytes, total: breakdown.totalBytes, color: accentColor.opacity(0.35))
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        return VStack(alignment: .leading, spacing: 10) {
            DetailRow(color: accentColor, label: String(localized: "Used"),
                      value: StatsFormatting.percentage(breakdown.usedPercentage))
            totalsSection
            breakdownSection
        }
    }

    private func formattedBytes(_ value: UInt64) -> String {
        StatsFormatting.bytes(value)
    }
}

private struct MemoryBreakdownRow: View {
    let label: String
    let value: UInt64
    let total: UInt64
    let color: Color

    var body: some View {
        let percent = total > 0 ? Double(value) / Double(total) * 100 : 0
        return DetailRow(color: color, label: label, value: "\(StatsFormatting.bytes(value)) · \(StatsFormatting.percentage(percent))")
    }
}

private struct MemoryHealthView: View {
    let breakdown: MemoryBreakdown
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MemoryPressureIndicator(pressure: breakdown.pressure)
            Divider().padding(.vertical, 4)
            SwapUsageView(swap: breakdown.swap, accentColor: accentColor)
        }
    }
}

private struct MemoryPressureIndicator: View {
    let pressure: MemoryPressure

    private var status: (title: String, color: Color, description: String) {
        switch pressure.level {
        case .normal:
            return (String(localized: "Normal"), Color.green, String(localized: "System memory pressure is nominal."))
        case .warning:
            return (String(localized: "Warning"), Color.orange, String(localized: "Memory pressure is elevated. Closing apps may help."))
        case .critical:
            return (String(localized: "Critical"), Color.red, String(localized: "Memory pressure is critical; the system may purge aggressively."))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pressure")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack {
                Capsule()
                    .fill(status.color.opacity(0.16))
                    .overlay(
                        HStack(spacing: 8) {
                            Circle()
                                .fill(status.color)
                                .frame(width: 10, height: 10)
                            Text(status.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(status.color)
                        }
                        .padding(.horizontal, 12)
                    )
                    .frame(height: 28)
                Spacer()
            }

            Text(status.description)
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }
}

private struct SwapUsageView: View {
    let swap: MemorySwap
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Swap")
                .font(.caption)
                .foregroundColor(.secondary)

            if swap.totalBytes > 0 {
                DetailRow(color: accentColor.opacity(0.85), label: String(localized: "Used"), value: StatsFormatting.bytes(swap.usedBytes))
                DetailRow(color: accentColor.opacity(0.55), label: String(localized: "Free"), value: StatsFormatting.bytes(swap.freeBytes))
                DetailRow(color: nil, label: String(localized: "Total"), value: StatsFormatting.bytes(swap.totalBytes))
                SwapUsageBar(usedBytes: swap.usedBytes, totalBytes: swap.totalBytes, tint: accentColor)
                    .frame(height: 8)
            } else {
                Text("Swap is disabled on this system.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
    }
}

private struct SwapUsageBar: View {
    let usedBytes: UInt64
    let totalBytes: UInt64
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let progress = totalBytes > 0 ? min(max(Double(usedBytes) / Double(totalBytes), 0), 1) : 0
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint.opacity(0.8))
                    .frame(width: width * progress)
            }
        }
    }
}
