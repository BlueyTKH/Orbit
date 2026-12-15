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

struct OrbitStatsDetailPanel<Content: View>: View {
    let title: Text
    let symbol: String
    let closeLabel: LocalizedStringKey
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .foregroundStyle(OrbitNotchPalette.signal)
                    .accessibilityHidden(true)
                title
                    .font(.system(size: 17, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(.white.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(closeLabel))
                .help(Text(closeLabel))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            Rectangle().fill(OrbitNotchPalette.rule).frame(height: 1)
                .accessibilityHidden(true)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
        }
        .foregroundStyle(OrbitNotchPalette.ink)
        .environment(\.colorScheme, .dark)
        .background(OrbitNotchPalette.well)
    }
}

struct RankedProcessPopover: View {
    let reading: OrbitStatsReading

    var body: some View {
        OrbitStatsDetailPanel(
            title: Text(reading.metric.title),
            symbol: reading.metric.symbol,
            closeLabel: "Close metric details"
        ) {
            liveTimeline
            details
        }
        .frame(width: 430, height: 420)
    }

    private var liveTimeline: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 20) {
                latestReading(
                    reading.metric.isRate ? reading.metric.directions.first : String(localized: "Current reading"),
                    value: reading.value, tint: OrbitNotchPalette.signal
                )
                if let other = reading.secondary {
                    latestReading(reading.metric.directions.second, value: other, tint: OrbitNotchPalette.violet)
                }
            }

            if reading.series.allSatisfy({ $0.points.isEmpty }) {
                Text("No history yet")
                    .font(.caption)
                    .foregroundStyle(OrbitNotchPalette.quietInk)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            } else {
                OrbitStatsTimeline(reading: reading)
                    .frame(height: 66)
            }
        }
        .padding(12)
        .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
    }

    private func latestReading(_ label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(OrbitNotchPalette.label)
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 26, weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var details: some View {
        switch reading.metric {
        case .cpu: CPUStatsDetailView()
        case .memory: MemoryStatsDetailView()
        case .gpu: GPUStatsDetailView()
        case .network: NetworkStatsDetailView()
        case .disk: DiskStatsDetailView()
        case .battery: EmptyView()
        }
    }
}
