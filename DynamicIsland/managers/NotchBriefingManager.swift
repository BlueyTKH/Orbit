import AppKit
import Combine
import Defaults

enum NotchBriefing: Equatable {
    case weather(LockScreenWeatherSnapshot)
    case morning(MorningBriefing)

    var compactHeight: CGFloat { 30 }

    static func temperature(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let rounded = value.rounded()
        if rounded == 0 { return "0°" }
        return rounded.formatted(.number.precision(.fractionLength(0))) + "°"
    }

    var wingWidth: CGFloat {
        guard case .weather(let weather) = self else { return 80 }
        return min(112, max(80, CGFloat(weather.description.count) * 5 + 23))
    }

    func surface(closed: CGSize, island: Bool, detailed: Bool) -> CGSize {
        if detailed {
            switch self {
            case .weather: return CGSize(width: max(360, closed.width + 112), height: island ? 148 : 164)
            case .morning(let summary): return CGSize(width: max(380, closed.width + 112), height: summary.detailHeight)
            }
        }
        if island { return CGSize(width: min(240, max(200, 2 * wingWidth + 40)), height: compactHeight) }
        return CGSize(width: closed.width + wingWidth * 2 + 24, height: closed.height)
    }
}

struct MorningBriefing: Equatable {
    let events: [EventModel]
    let reminders: [EventModel]
    let calendarAvailable: Bool
    let remindersAvailable: Bool
    let battery: Int?
    let charging: Bool

    var detailHeight: CGFloat {
        let visibleItems = events.count + reminders.count
        return visibleItems == 0 ? 128 : visibleItems <= 2 ? 178 : 236
    }

    func nextEvent(at time: Date) -> EventModel? {
        events.first { !$0.isAllDay && $0.end > time } ?? events.first { $0.isAllDay }
    }

    init(items: [EventModel], calendarAvailable: Bool, remindersAvailable: Bool, battery: Int?, charging: Bool) {
        events = items.filter { !$0.type.isReminder && $0.attendance != .declined }.sorted { $0.start < $1.start }
        reminders = items.filter { $0.type == .reminder(completed: false) }
        self.calendarAvailable = calendarAvailable
        self.remindersAvailable = remindersAvailable
        self.battery = battery
        self.charging = charging
    }
}

enum BriefingSchedule {
    static let weatherIntervals = [10, 15, 30, 60, 120, 240]
    static let glanceDuration: TimeInterval = 10

    static let glanceChoices = [6, 10, 15, 20, 30, 60]

    static func hoverFrame(screen: CGRect, surface: CGSize, inset: CGFloat, expanded: Bool) -> CGRect {
        let bounds = CGRect(x: screen.midX - surface.width / 2, y: screen.maxY - inset - surface.height,
                            width: surface.width, height: surface.height)
        return (expanded ? bounds.insetBy(dx: -2, dy: -2) : bounds).intersection(screen)
    }

    static func permitsExpansion(show: Bool, type: SneakContentType) -> Bool {
        !show || type == .recording
    }

    static func weatherIsDue(now: Date, lastShown: Date?, minutes: Int) -> Bool {
        let interval = weatherIntervals.contains(minutes) ? minutes : 60
        return lastShown.map { now.timeIntervalSince($0) >= TimeInterval(interval * 60) } ?? true
    }

    static func morningIsDue(now: Date, lastShown: Date?, minutesAfterMidnight: Int, calendar: Calendar) -> Bool {
        if let lastShown, calendar.isDate(lastShown, inSameDayAs: now) { return false }
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let scheduled = min(719, max(0, minutesAfterMidnight))
        return minutes >= scheduled && minutes < 720
    }
}

@MainActor
final class NotchBriefingManager: ObservableObject {
    static let shared = NotchBriefingManager()

    private(set) var presentationID = UUID()
    @Published private(set) var report: NotchBriefing?
    @Published private(set) var previewStatus: String?
    private weak var app: AppDelegate?
    private var eligiblePanels = Set<ObjectIdentifier>()
    private var scheduleTask: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?
    private var visiblePanels = Set<ObjectIdentifier>()
    private var subscriptions = Set<AnyCancellable>()
    private var suspended = Set<Notification.Name>()
    private var scheduledWeather = false
    private var glanceComplete = false
    private var hoveredPanels = Set<ObjectIdentifier>()
    private var preparing = false
    private var retryWeatherAfter = Date.distantPast
    var suppressesBacklight: Bool { report != nil && !LockScreenManager.isLockedSnapshot }

    func start(app: AppDelegate) {
        self.app = app
        guard scheduleTask == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        for (pause, resume) in [(NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification),
                                (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification),
                                (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification)] {
            center.publisher(for: pause).sink { [weak self] _ in
                self?.suspend(for: pause)
            }.store(in: &subscriptions)
            center.publisher(for: resume).sink { [weak self] _ in
                self?.resume(from: pause)
            }.store(in: &subscriptions)
        }
        scheduleTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled {
                await self.checkSchedule()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func suspend(for reason: Notification.Name) {
        suspended.insert(reason)
        dismiss()
    }

    func resume(from reason: Notification.Name) {
        suspended.remove(reason)
    }

    func setEligibility(_ eligible: Bool, panel: ObjectIdentifier) {
        if eligible { eligiblePanels.insert(panel) }
        else {
            eligiblePanels.remove(panel)
            setVisible(nil, panel: panel)
            guard eligiblePanels.isEmpty, report != nil else { return }
            dismiss()
        }
    }

    func setHover(_ hovering: Bool, panel: ObjectIdentifier) {
        if hovering, report != nil { hoveredPanels.insert(panel) }
        else { hoveredPanels.remove(panel) }
        if hoveredPanels.isEmpty && glanceComplete { dismiss() }
    }

    func dismiss() {
        expiryTask?.cancel()
        expiryTask = nil
        visiblePanels.removeAll()
        glanceComplete = false
        scheduledWeather = false
        hoveredPanels.removeAll()
        if report != nil { report = nil }
    }

    func previewWeather() async {
        guard !preparing else { return }
        guard canPresent else { previewStatus = "Close the notch or wait for the current activity to finish."; return }
        previewStatus = "Loading weather…"
        let shown = await showWeather(scheduled: false)
        previewStatus = shown ? nil : "Weather is unavailable. Check your weather location and provider."
    }

    func previewMorning() async {
        guard !preparing else { return }
        guard canPresent else { previewStatus = "Close the notch or wait for the current activity to finish."; return }
        previewStatus = nil
        await showMorning(scheduled: false)
    }

    private var canPresent: Bool {
        suspended.isEmpty && !LockScreenManager.isLockedSnapshot && !eligiblePanels.isEmpty
    }

    private func checkSchedule() async {
        if LockScreenManager.isLockedSnapshot {
            if report != nil { dismiss() }
            return
        }
        guard report == nil, !preparing, canPresent else { return }
        let now = Date()
        if Defaults[.enableMorningBriefing], BriefingSchedule.morningIsDue(now: now,
            lastShown: Defaults[.lastMorningBriefing], minutesAfterMidnight: Defaults[.morningBriefingTime],
            calendar: .current) {
            await showMorning(scheduled: true)
        } else if Defaults[.enableWeatherBriefing], now >= retryWeatherAfter,
                  BriefingSchedule.weatherIsDue(now: now, lastShown: Defaults[.lastWeatherBriefing],
                    minutes: Defaults[.weatherBriefingInterval]) {
            _ = await showWeather(scheduled: true)
        }
    }

    private func showWeather(scheduled: Bool) async -> Bool {
        preparing = true
        defer { preparing = false }
        guard let weather = await LockScreenWeatherManager.shared.weatherForBriefing() else {
            retryWeatherAfter = Date().addingTimeInterval(5 * 60)
            return false
        }
        guard canPresent, !scheduled || Defaults[.enableWeatherBriefing] else { return false }
        present(.weather(weather), scheduledWeather: scheduled)
        return true
    }

    private func showMorning(scheduled: Bool) async {
        preparing = true
        defer { preparing = false }
        let calendar = CalendarManager.shared
        let day = Date()
        let items = await calendar.itemsForMorningBriefing(on: day)
        let showReminders = Defaults[.morningBriefingShowsReminders]
        let showBattery = Defaults[.morningBriefingShowsBattery]
        guard canPresent, Calendar.current.isDateInToday(day),
              !scheduled || Defaults[.enableMorningBriefing] else { return }
        let battery = showBattery ? BatteryMenuSnapshot.read() : nil
        present(.morning(.init(items: showReminders ? items : items.filter { !$0.type.isReminder },
            calendarAvailable: calendar.hasCalendarAccess, remindersAvailable: showReminders && calendar.hasReminderAccess,
            battery: battery?.level, charging: battery?.charging ?? false)))
        if scheduled { Defaults[.lastMorningBriefing] = Date() }
    }

    func present(_ next: NotchBriefing, scheduledWeather: Bool = false) {
        dismiss()
        app?.prepareNotchBriefing(next)
        self.scheduledWeather = scheduledWeather
        presentationID = UUID()
        report = next
    }

    func setVisible(_ displayed: NotchBriefing?, panel: ObjectIdentifier) {
        guard let displayed, displayed == report else {
            visiblePanels.remove(panel)
            if visiblePanels.isEmpty {
                expiryTask?.cancel()
                expiryTask = nil
            }
            return
        }
        guard visiblePanels.insert(panel).inserted, expiryTask == nil, !glanceComplete else { return }
        let started = Date()
        let chosen = Defaults[.briefingGlanceSeconds]
        let duration = BriefingSchedule.glanceChoices.contains(chosen) ? Double(chosen) : BriefingSchedule.glanceDuration
        expiryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.finishGlance(started: started)
        }
    }

    func finishGlance(started: Date) {
        guard canPresent, !visiblePanels.isEmpty, report != nil, !glanceComplete else { return }
        glanceComplete = true
        if scheduledWeather { Defaults[.lastWeatherBriefing] = started }
        if hoveredPanels.isEmpty { dismiss() }
    }
}
