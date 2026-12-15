import SwiftUI
import Defaults

enum NotchHomeClock: Equatable {
    case countdown
    case stopwatch
    case alarm

    var replacesCalendar: Bool { self == .countdown || self == .stopwatch }

    static func active(timerRunning: Bool, stopwatchRunning: Bool,
                       alarmScheduled: Bool, musicPlaying: Bool) -> Self? {
        if timerRunning { return .countdown }
        if stopwatchRunning { return .stopwatch }
        return alarmScheduled && !musicPlaying ? .alarm : nil
    }
}

struct NotchClockTools: View {
    private enum Tool: String, CaseIterable, Identifiable {
        case stopwatch, alarm

        var id: Self { self }
        var title: LocalizedStringKey { self == .stopwatch ? "Stopwatch" : "Alarm" }
        var icon: String { self == .stopwatch ? "stopwatch" : "bell" }
        var tint: Color { self == .stopwatch ? OrbitNotchPalette.signal : OrbitNotchPalette.amber }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var clock = OrbitClock.shared
    @State private var tool: Tool = .stopwatch
    @State private var selectedTime = Date.now.addingTimeInterval(3600)

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                ForEach(Tool.allCases) { item in
                    Button {
                        tool = item
                    } label: {
                        Label(item.title, systemImage: item.icon)
                            .font(OrbitNotchPalette.label)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(tool == item ? item.tint : OrbitNotchPalette.quietInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background(item.tint.opacity(tool == item ? 0.12 : 0), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tool == item ? .isSelected : [])
                }
            }

            ZStack(alignment: .topLeading) {
                switch tool {
                case .stopwatch:
                    NotchStopwatchControls()
                        .transition(.opacity)
                case .alarm:
                    alarm
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .notchClockPane(alignment: .topLeading)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: tool)
        .onAppear {
            if clock.alarmDate != nil && clock.stopwatchStart == nil { tool = .alarm }
        }
    }

    private var alarm: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                if let date = clock.alarmDate {
                    Text(date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                        .font(.system(size: 17, weight: .medium).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(OrbitNotchPalette.ink)
                    Spacer(minLength: 0)
                    NotchClockButton("Cancel alarm", icon: "xmark", action: clock.cancelAlarm)
                } else {
                    DatePicker("Alarm time", selection: $selectedTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .controlSize(.small)
                        .fixedSize()
                    Spacer(minLength: 0)
                    NotchClockButton("Set alarm", icon: "bell.badge", tint: OrbitNotchPalette.amber, showsTitle: true) {
                        if let next = OrbitClock.nextAlarm(at: selectedTime, after: .now) {
                            clock.setAlarm(next)
                            DynamicIslandViewCoordinator.shared.clockActivityDidStart()
                        }
                    }
                }
            }

            Text("Rings when the Mac is awake and the lid is open.")
                .font(OrbitNotchPalette.caption)
                .foregroundStyle(OrbitNotchPalette.quietInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct NotchStopwatchCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Stopwatch", systemImage: "stopwatch")
                .font(OrbitNotchPalette.label)
                .foregroundStyle(OrbitNotchPalette.signal)
            NotchStopwatchControls()
        }
        .notchClockPane()
    }
}

struct NotchAlarmCard: View {
    let date: Date
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Alarm set", systemImage: "bell")
                .font(OrbitNotchPalette.label)
                .foregroundStyle(OrbitNotchPalette.amber)
            Text(date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                .font(.system(size: 24, weight: .medium).monospacedDigit())
                .foregroundStyle(OrbitNotchPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            NotchClockButton("Cancel alarm", icon: "xmark", action: cancel)
        }
        .notchClockPane()
    }
}

private struct NotchStopwatchControls: View {
    @ObservedObject private var clock = OrbitClock.shared

    private var isRunning: Bool { clock.stopwatchStart != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TimelineView(.animation(minimumInterval: 0.1, paused: !isRunning)) { _ in
                Text(clock.stopwatchReading())
                    .font(.system(size: 25, weight: .semibold).monospacedDigit())
                    .foregroundStyle(OrbitNotchPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }

            HStack(spacing: 4) {
                NotchClockButton(
                    isRunning ? "Pause stopwatch" : clock.stopwatchAccumulated == .zero ? "Start stopwatch" : "Resume stopwatch",
                    icon: isRunning ? "pause.fill" : "play.fill",
                    tint: OrbitNotchPalette.signal
                ) {
                    let starting = !isRunning
                    clock.toggleStopwatch()
                    if starting { DynamicIslandViewCoordinator.shared.clockActivityDidStart() }
                }
                NotchClockButton("Reset stopwatch", icon: "arrow.counterclockwise", action: clock.resetStopwatch)
                    .disabled(!isRunning && clock.stopwatchAccumulated == .zero)
            }
        }
    }
}

struct NotchCountdownCard: View {
    @ObservedObject private var timer = TimerManager.shared
    @Default(.timerIconColorMode) private var colorMode
    @Default(.timerSolidColor) private var solidColor
    @Default(.timerShowsProgress) private var showsProgress
    @Default(.timerProgressStyle) private var progressStyle

    private var tint: Color {
        if timer.isOvertime { return .red }
        return colorMode == .solid ? solidColor : timer.activePreset?.color ?? timer.timerColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(timer.timerName.isEmpty || timer.timerName == String(localized: "Custom Timer")
                  ? String(localized: "Timer") : timer.timerName, systemImage: "timer")
                .font(OrbitNotchPalette.label)
                .foregroundStyle(tint)
                .lineLimit(1)

            HStack(spacing: 8) {
                if showsProgress && progressStyle == .ring {
                    let progress = min(max(timer.progress, 0), 1)
                    Circle()
                        .strokeBorder(.white.opacity(0.14), lineWidth: 2)
                        .overlay {
                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                }
                Text(timer.formattedRemainingTime())
                    .font(.system(size: 24, weight: .semibold).monospacedDigit())
                    .foregroundStyle(OrbitNotchPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }

            if showsProgress && progressStyle == .bar {
                GeometryReader { space in
                    Capsule().fill(.white.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(tint)
                                .frame(width: space.size.width * min(max(timer.progress, 0), 1))
                        }
                }
                .frame(height: 3)
                .accessibilityHidden(true)
            }

            if timer.allowsManualInteraction {
                HStack(spacing: 4) {
                    if !timer.isOvertime {
                        if timer.isPaused {
                            NotchClockButton("Resume timer", icon: "play.fill") {
                                timer.resumeTimer()
                                DynamicIslandViewCoordinator.shared.clockActivityDidStart()
                            }
                        } else {
                            NotchClockButton("Pause timer", icon: "pause.fill", action: timer.pauseTimer)
                        }
                    }
                    NotchClockButton("Stop timer", icon: "stop.fill") { timer.stopTimer() }
                }
            }
        }
        .notchClockPane()
    }
}

extension View {
    func notchClockPane(alignment: Alignment = .leading) -> some View {
        padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .orbitPanel()
    }
}

struct NotchClockButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: LocalizedStringKey
    let icon: String
    var tint: Color = OrbitNotchPalette.ink
    var showsTitle = false
    let action: () -> Void

    init(_ title: LocalizedStringKey, icon: String, tint: Color = OrbitNotchPalette.ink,
         showsTitle: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.showsTitle = showsTitle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(ClockButtonLabelStyle(showsTitle: showsTitle))
                .font(OrbitNotchPalette.label)
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .frame(minWidth: 32, minHeight: 26)
                .background(tint.opacity(0.12), in: .capsule)
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }

    private struct ClockButtonLabelStyle: LabelStyle {
        let showsTitle: Bool

        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon
                if showsTitle {
                    configuration.title
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }
}
