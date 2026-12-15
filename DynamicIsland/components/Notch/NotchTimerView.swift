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

struct NotchTimerView: View {
    @ObservedObject var timerManager = TimerManager.shared
    @Default(.enableTimerFeature) var enableTimerFeature
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.timerIconColorMode) private var colorMode
    @Default(.timerSolidColor) private var solidColor
    @Default(.timerInputStyle) private var timerInputStyle

    @AppStorage("customTimerDuration") private var customTimerDuration: Double = 600
    @State private var customHours: Int = 0
    @State private var customMinutes: Int = 10
    @State private var customSeconds: Int = 0
    @State private var isSyncingCustomDuration = false

    var body: some View {
        Group {
            if enableTimerFeature {
                GeometryReader { space in
                    let toolsWidth = min(250, space.size.width * 0.44)
                    let timerWidth = max(0, space.size.width - toolsWidth - 12)
                    HStack(spacing: 12) {
                        ZStack {
                            if timerManager.isTimerActive {
                                NotchCountdownCard()
                                    .transition(.opacity)
                            } else {
                                customTimerComposer(width: timerWidth)
                                    .transition(.opacity)
                            }
                        }
                        .frame(width: timerWidth)
                        NotchClockTools()
                            .frame(width: toolsWidth)
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: timerManager.isTimerActive)
                }
                .frame(height: 130)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .onAppear { syncCustomDuration(with: customTimerDuration) }
                .onChange(of: customTimerDuration) { _, newValue in syncCustomDuration(with: newValue) }
                .onChange(of: customHours) { _, _ in updateStoredCustomDuration() }
                .onChange(of: customMinutes) { _, _ in updateStoredCustomDuration() }
                .onChange(of: customSeconds) { _, _ in updateStoredCustomDuration() }
            } else {
                disabledState
            }
        }
    }

    private func customTimerComposer(width: CGFloat) -> some View {
        Group {
            if timerInputStyle == .ruler {
                RulerTimerPicker(
                    hours: $customHours,
                    minutes: $customMinutes,
                    seconds: $customSeconds,
                    tintColor: timerAccentColor,
                    startAction: startCustomTimer
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    DurationInputRow(
                        hours: $customHours,
                        minutes: $customMinutes,
                        seconds: $customSeconds,
                        fieldWidth: width >= 246 ? 64 : max(32, (width - 42) / 3)
                    )
                    HStack(spacing: 10) {
                        NotchClockButton("Start timer", icon: "play.fill", tint: timerAccentColor,
                                         showsTitle: true, action: startCustomTimer)
                            .disabled(customDurationInSeconds == 0)
                        NotchClockButton("Reset duration", icon: "arrow.counterclockwise", action: resetCustomTimerInputs)
                    }
                }
            }
        }
        .notchClockPane()
    }

    private var disabledState: some View {
        VStack(spacing: 16) {
            Image(systemName: "timer.slash")
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(.secondary)

            Text("Timer is off")
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .fontWeight(.medium)

            Text("Enable the timer feature in Settings to access this tab.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var timerAccentColor: Color {
        colorMode == .solid ? solidColor : timerManager.timerColor
    }

    private var customDurationInSeconds: TimeInterval {
        TimeInterval(customHours * 3600 + customMinutes * 60 + customSeconds)
    }

    private func startCustomTimer() {
        guard customDurationInSeconds > 0 else { return }
        timerManager.startTimer(duration: customDurationInSeconds, name: String(localized: "Timer"))
        DynamicIslandViewCoordinator.shared.clockActivityDidStart()
    }

    private func resetCustomTimerInputs() {
        withAnimation(.smooth(duration: 0.2)) {
            customHours = 0
            customMinutes = 0
            customSeconds = 0
        }
        customTimerDuration = 0
    }

    private func syncCustomDuration(with value: Double) {
        isSyncingCustomDuration = true
        let components = TimerPreset.components(for: value)
        customHours = components.hours
        customMinutes = components.minutes
        customSeconds = components.seconds
        isSyncingCustomDuration = false
    }

    private func updateStoredCustomDuration() {
        guard !isSyncingCustomDuration else { return }
        customTimerDuration = customDurationInSeconds
    }
}

private struct DurationInputRow: View {
    @Binding var hours: Int
    @Binding var minutes: Int
    @Binding var seconds: Int
    let fieldWidth: CGFloat

    init(
        hours: Binding<Int>,
        minutes: Binding<Int>,
        seconds: Binding<Int>,
        fieldWidth: CGFloat = 64
    ) {
        _hours = hours
        _minutes = minutes
        _seconds = seconds
        self.fieldWidth = fieldWidth
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            DurationField(label: String(localized: "Hours"), value: $hours, range: 0...23, width: fieldWidth)
            if fieldWidth >= 60 { colon }
            DurationField(label: String(localized: "Minutes"), value: $minutes, range: 0...59, width: fieldWidth)
            if fieldWidth >= 60 { colon }
            DurationField(label: String(localized: "Seconds"), value: $seconds, range: 0...59, width: fieldWidth)
        }
    }

    private var colon: some View {
        Text(":")
            .font(.system(size: 26, weight: .black, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.65))
    }
}

private struct DurationField: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let width: CGFloat

    init(
        label: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        width: CGFloat = 64
    ) {
        self.label = label
        _value = value
        self.range = range
        self.width = width
    }

    var body: some View {
        VStack(spacing: 6) {
            TextField("00", text: binding)
                .font(.system(size: 28, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .textFieldStyle(.plain)
                .accessibilityLabel(Text(label))
                .foregroundColor(.white)
                .tint(.white)
                .frame(width: width, height: 46)
                .orbitPanel(radius: 12)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text(label)
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.65))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityHidden(true)
        }
        .frame(width: width)
    }

    private var binding: Binding<String> {
        Binding<String>(
            get: { String(format: "%02d", value) },
            set: { newValue in
                let digits = newValue.filter { $0.isNumber }
                let number = min(max(range.lowerBound, Int(digits) ?? 0), range.upperBound)
                value = number
            }
        )
    }
}

#Preview {
    NotchTimerView()
        .environmentObject(DynamicIslandViewModel())
        .frame(width: 600, height: 320)
        .background(.black)
}
