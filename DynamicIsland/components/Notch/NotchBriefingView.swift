import SwiftUI
import Defaults

/// Animate the shell and its top-edge fill in one transaction. With stable
/// briefing state, other activities keep their own animation transactions.
struct BriefingMotion: ViewModifier {
    let reduced: Bool
    let visible: Bool
    let detailed: Bool

    func body(content: Content) -> some View {
        content
            .animation(reduced ? nil : .smooth(duration: 0.30), value: visible)
            .animation(reduced ? nil : .smooth(duration: 0.22), value: detailed)
    }
}

struct NotchBriefingView: View {
    let report: NotchBriefing
    let closed: CGSize
    let island: Bool
    let detailed: Bool
    let recording: Bool
    @Default(.briefingColour) private var colour
    @Default(.morningBriefingShowsReminders) private var showReminders

    private var accent: Color {
        switch colour {
        case "mint": return .mint
        case "sunset": return Color(red: 1, green: 0.72, blue: 0.52)
        default: return Color(red: 0.53, green: 0.81, blue: 1)
        }
    }

    private var title: String {
        switch report {
        case .weather(let weather): return weather.description.localizedCapitalized
        case .morning: return "Today"
        }
    }

    private var symbol: String {
        switch report {
        case .weather(let weather): return weather.symbolName
        case .morning: return "sunrise.fill"
        }
    }

    private var readout: String {
        switch report {
        case .weather(let weather): return weather.temperatureText
        case .morning(let briefing): return briefing.battery.map { "\($0)%" } ?? "Summary"
        }
    }

    var body: some View {
        let size = report.surface(closed: closed, island: island, detailed: detailed)
        Group {
            if detailed {
                detailBody
                    .padding(.horizontal, 18)
                    .padding(.top, island ? 10 : closed.height)
                    .padding(.bottom, 10)
            } else {
                HStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Image(systemName: symbol)
                            .symbolRenderingMode(.multicolor)
                        Text(title).lineLimit(1).minimumScaleFactor(0.82)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: island ? nil : report.wingWidth, alignment: .leading)
                    .frame(maxWidth: island ? .infinity : nil, alignment: .leading)

                    if !island { Color.clear.frame(width: closed.width) }

                    HStack(spacing: 5) {
                        recordingDot
                        Text(readout)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(width: island ? nil : report.wingWidth, alignment: .trailing)
                    .frame(maxWidth: island ? .infinity : nil, alignment: .trailing)
                }
                .padding(.horizontal, island ? 13 : 12)
                .frame(height: size.height)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .foregroundStyle(OrbitNotchPalette.ink)
        .accessibilityElement(children: detailed ? .contain : .combine)
    }

    private var detailBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: symbol).symbolRenderingMode(.multicolor)
                Text(title).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                Spacer()
                recordingDot
                if case .weather = report {
                    Text(readout).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                }
            }
            switch report {
            case .weather(let weather): weatherDetail(weather)
            case .morning(let briefing): morningDetail(briefing)
            }
        }
    }

    @ViewBuilder
    private var recordingDot: some View {
        if recording {
            Circle().fill(.red).frame(width: 5, height: 5)
                .accessibilityLabel("Recording")
        }
    }

    private func weatherDetail(_ weather: LockScreenWeatherSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                if let high = weather.temperatureInfo?.displayMaximum, let low = weather.temperatureInfo?.displayMinimum {
                    Label("\(high)° / \(low)°", systemImage: "thermometer.medium")
                        .accessibilityLabel("High \(high) degrees, low \(low) degrees")
                }
                if let rain = weather.details?.precipitationProbability {
                    Label("\(rain)% rain", systemImage: "drop")
                }
                if let wind = weather.details?.windSpeed, wind.isFinite {
                    Label("\(wind.formatted(.number.precision(.fractionLength(0)))) \(weather.details?.windSpeedUnit ?? "")", systemImage: "wind")
                }
            }
            .font(.caption)
            .foregroundStyle(OrbitNotchPalette.quietInk)
            .lineLimit(1)

            if let hourly = weather.details?.hourly, !hourly.isEmpty {
                HStack(spacing: 5) {
                    ForEach(Array(hourly.prefix(5).enumerated()), id: \.offset) { _, hour in
                        VStack(spacing: 3) {
                            Text(hour.time).font(.caption2).lineLimit(1)
                            Image(systemName: hour.symbolName).symbolRenderingMode(.multicolor)
                            Text(NotchBriefing.temperature(hour.temperature))
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(alignment: .top) {
                            Rectangle()
                                .fill(accent.opacity(0.44))
                                .frame(height: 1)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                }
            } else if let location = weather.locationName {
                Text(location).font(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
        }
    }

    private func morningDetail(_ briefing: MorningBriefing) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if let next = briefing.nextEvent(at: Date()) {
                Label("Next · " + next.title, systemImage: "calendar")
                    .font(.caption.weight(.semibold)).lineLimit(1).foregroundStyle(accent)
            } else if briefing.calendarAvailable {
                Text("No more events today").font(.caption).foregroundStyle(.white.opacity(0.65))
            }
            HStack(spacing: 12) {
                if showReminders && briefing.remindersAvailable {
                    Label("Due: \(briefing.reminders.count)", systemImage: "checklist")
                }
                if let battery = briefing.battery {
                    Label("Mac \(battery)%" + (briefing.charging ? " · Charging" : ""),
                          systemImage: briefing.charging ? "bolt.fill" : "battery.75percent")
                }
            }
            .font(.caption).foregroundStyle(accent)
            .lineLimit(1)
            if !briefing.events.isEmpty || !briefing.reminders.isEmpty || !briefing.calendarAvailable
                || (showReminders && !briefing.remindersAvailable) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if !briefing.events.isEmpty || !briefing.calendarAvailable {
                            agendaSection("Calendar", items: briefing.events, access: briefing.calendarAvailable)
                        }
                        if showReminders && (!briefing.reminders.isEmpty || !briefing.remindersAvailable) {
                            agendaSection("Reminders", items: briefing.reminders, access: briefing.remindersAvailable)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func agendaSection(_ title: String, items: [EventModel], access: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(accent)
            if !access {
                Text("Access unavailable").foregroundStyle(.white.opacity(0.65))
            } else {
                ForEach(items) { item in
                    HStack {
                        Text(item.title).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(item.isAllDay ? "All day" : item.start.formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
        }
        .font(.caption)
    }
}

struct NotchBriefingSettings: View {
    @Default(.enableWeatherBriefing) private var weatherEnabled
    @Default(.lastWeatherBriefing) private var lastWeather
    @Default(.weatherBriefingInterval) private var interval
    @Default(.enableMorningBriefing) private var morningEnabled
    @Default(.morningBriefingTime) private var morningTime
    @Default(.briefingGlanceSeconds) private var glanceSeconds
    @Default(.briefingExpandsOnHover) private var expandOnHover
    @Default(.briefingColour) private var colour
    @Default(.morningBriefingShowsReminders) private var showsReminders
    @Default(.morningBriefingShowsBattery) private var showsBattery
    @ObservedObject private var manager = NotchBriefingManager.shared

    var body: some View {
        Section("Notch briefings") {
            Toggle("Weather report", isOn: $weatherEnabled)
            Picker("Show weather every", selection: $interval) {
                ForEach(BriefingSchedule.weatherIntervals, id: \.self) { minutes in
                    Text(minutes < 60 ? "\(minutes) minutes" : minutes == 60 ? "1 hour" : "\(minutes / 60) hours")
                        .tag(minutes)
                }
            }
            .disabled(!weatherEnabled)
            if weatherEnabled {
                if let lastWeather {
                    LabeledContent("Last weather report", value: lastWeather.formatted(date: .abbreviated, time: .shortened))
                }
                Text("If your Mac sleeps or another activity interrupts, one current report appears when the notch is available again.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Daily summary", isOn: $morningEnabled)
            DatePicker("Morning time", selection: Binding(get: { morningDate }, set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                morningTime = min(719, (parts.hour ?? 8) * 60 + (parts.minute ?? 0))
            }), in: morningRange, displayedComponents: .hourAndMinute)
            .disabled(!morningEnabled)
            Toggle("Include due reminders", isOn: $showsReminders).disabled(!morningEnabled)
            Toggle("Include Mac battery", isOn: $showsBattery).disabled(!morningEnabled)
            Picker("Report duration", selection: $glanceSeconds) {
                ForEach(BriefingSchedule.glanceChoices, id: \.self) { seconds in
                    Text("\(seconds) seconds").tag(seconds)
                }
            }
            Toggle("Expand reports on hover", isOn: $expandOnHover)
            Picker("Report accent", selection: $colour) {
                Text("Sky").tag("sky")
                Text("Mint").tag("mint")
                Text("Sunset").tag("sunset")
            }
            Text("Click a report for details. Weather uses Orbit’s weather provider and location.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Preview weather") { Task { await manager.previewWeather() } }
                Button("Preview daily summary") { Task { await manager.previewMorning() } }
            }
            if let status = manager.previewStatus { Text(status).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private var morningRange: ClosedRange<Date> {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(bySettingHour: 11, minute: 59, second: 0, of: start) ?? start
        return start...end
    }

    private var morningDate: Date {
        let minutes = min(719, max(0, morningTime))
        return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0,
            of: morningRange.lowerBound) ?? morningRange.lowerBound
    }
}
