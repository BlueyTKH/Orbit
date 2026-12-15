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
import Defaults

struct NotchStatsView: View {
    @ObservedObject private var stats = StatsManager.shared
    @ObservedObject private var battery = BatteryHistoryManager.shared
    @EnvironmentObject private var vm: DynamicIslandViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.enableStatsFeature) private var enabled
    @Default(.statsDefaultMetric) private var defaultMetric
    @Default(.showCpuGraph) private var showsCPU
    @Default(.showMemoryGraph) private var showsMemory
    @Default(.showGpuGraph) private var showsGPU
    @Default(.showNetworkGraph) private var showsNetwork
    @Default(.showDiskGraph) private var showsDisk
    @Default(.showBatteryGraph) private var showsBattery
    @State private var batteryViewerToken = UUID()
    @State private var selected: OrbitStatsMetric?
    @State private var details: OrbitStatsMetric?
    @State private var hoveredMetric: OrbitStatsMetric?

    private var readings: [OrbitStatsReading] {
        var readings: [OrbitStatsReading] = []
        if showsCPU { readings.append(.percent(.cpu, stats.cpuUsageString, stats.cpuHistory)) }
        if showsMemory { readings.append(.percent(.memory, stats.memoryUsageString, stats.memoryHistory)) }
        if showsGPU { readings.append(.percent(.gpu, stats.gpuUsageString, stats.gpuHistory)) }
        if showsNetwork {
            readings.append(.paired(.network, primary: stats.networkDownloadString, secondary: stats.networkUploadString,
                                    first: stats.networkDownloadHistory, second: stats.networkUploadHistory))
        }
        if showsDisk {
            readings.append(.paired(.disk, primary: stats.diskReadString, secondary: stats.diskWriteString,
                                    first: stats.diskReadHistory, second: stats.diskWriteHistory))
        }
        if showsBattery && BatteryHistoryManager.batterySupported {
            let domain = BatteryHistoryManager.timeDomain(hours: 6, now: Date())
            let samples = BatteryHistoryManager.samples(battery.samples, in: domain)
            let charge = OrbitStatsReading(
                metric: .battery, value: battery.status?.percentage.map { "\($0)%" } ?? "—",
                series: [.init(label: String(localized: "Charge"), points: samples.map {
                    .init(position: $0.date.timeIntervalSince(domain.lowerBound) / (6 * 3600), value: Double($0.level))
                })]
            )
            readings.insert(charge, at: min(3, readings.count))
        }
        return readings
    }

    var body: some View {
        let currentReadings = readings
        Group {
            if enabled && !currentReadings.isEmpty {
                OrbitStatsPanel(readings: currentReadings, selected: timelineSelection, details: detailSelection,
                                hoveredMetric: $hoveredMetric) { reading in
                    detailContent(reading)
                }
            } else {
                OrbitStatsEmptyState(enabled: enabled)
            }
        }
        .onAppear { updateVisibility() }
        .onDisappear {
            details = nil
            hoveredMetric = nil
            vm.isStatsPopoverActive = false
            battery.setVisible(false, token: batteryViewerToken)
        }
        .onChange(of: vm.notchState) { _, _ in updateVisibility() }
        .onChange(of: enabled) { _, _ in updateVisibility() }
        .onChange(of: defaultMetric) { _, _ in selected = nil }
        .onChange(of: details) { _, metric in vm.isStatsPopoverActive = metric != nil }
        .onChange(of: currentReadings.map(\.metric)) { _, metrics in
            if let details, !metrics.contains(details) { self.details = nil }
            if let hoveredMetric, !metrics.contains(hoveredMetric) { self.hoveredMetric = nil }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: enabled)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: currentReadings.count)
    }

    private func updateVisibility() {
        battery.setVisible(enabled && vm.notchState == .open, token: batteryViewerToken)
    }

    private var timelineSelection: Binding<OrbitStatsMetric> {
        Binding(get: { selected ?? defaultMetric }, set: { selected = $0 })
    }

    private var detailSelection: Binding<OrbitStatsMetric?> {
        Binding(get: { details }, set: { metric in
            details = metric
            if metric == .battery { vm.isStatsPopoverActive = true }
        })
    }

    @ViewBuilder
    private func detailContent(_ reading: OrbitStatsReading) -> some View {
        if reading.metric == .battery {
            BatteryHistoryPopover()
        } else {
            RankedProcessPopover(reading: reading)
        }
    }
}
