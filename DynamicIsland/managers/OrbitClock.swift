import AppKit
import IOKit
import SwiftUI

@MainActor
final class OrbitClock: NSObject, ObservableObject {
    static let shared = OrbitClock(
        defaults: .standard,
        lidIsClosed: { OrbitClock.readLidState() }
    )

    @Published private(set) var alarmDate: Date?
    @Published private(set) var stopwatchStart: ContinuousClock.Instant?
    @Published private(set) var stopwatchAccumulated: Duration = .zero

    private let defaults: UserDefaults
    private let lidIsClosed: () -> Bool
    private let signal: ((Date) -> Void)?
    private var checkTimer: Timer?
    private var alarmPanel: NSPanel?
    private var alarmSound: NSSound?
    private var sleeping = false
    private var started = false
    private static let alarmKey = "orbitClockAlarmDate"
    private static let stopwatchKey = "orbitClockStopwatchState"

    init(defaults: UserDefaults, lidIsClosed: @escaping () -> Bool, signal: ((Date) -> Void)? = nil) {
        self.defaults = defaults
        self.lidIsClosed = lidIsClosed
        self.signal = signal
        alarmDate = defaults.object(forKey: Self.alarmKey) as? Date
        super.init()
        restoreStopwatch()
    }

    func start() {
        guard !started else { return }
        started = true
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(clockChanged), name: NSWorkspace.screensDidWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clockChanged), name: .NSSystemClockDidChange, object: nil)
        checkAlarm()
    }

    static func nextAlarm(at time: Date, after now: Date, calendar: Calendar = .current) -> Date? {
        let timeOfDay = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: timeOfDay,
                                 matchingPolicy: .nextTime, repeatedTimePolicy: .first)
    }

    func setAlarm(_ date: Date) {
        alarmDate = date
        defaults.set(date, forKey: Self.alarmKey)
        checkAlarm()
    }

    func cancelAlarm() {
        checkTimer?.invalidate()
        checkTimer = nil
        alarmDate = nil
        defaults.removeObject(forKey: Self.alarmKey)
    }

    @objc func willSleep() {
        sleeping = true
        checkTimer?.invalidate()
        checkTimer = nil
        alarmSound?.stop()
    }

    @objc func didWake() {
        sleeping = false
        checkAlarm()
    }

    @objc private func clockChanged() { checkAlarm() }

    func checkAlarm(now: Date = .now) {
        checkTimer?.invalidate()
        checkTimer = nil
        guard let alarmDate, !sleeping else { return }
        if now < alarmDate {
            scheduleCheck(at: alarmDate)
        } else if lidIsClosed() {
            // The Mac can already be running with the lid shut in clamshell mode.
            scheduleCheck(at: now.addingTimeInterval(2))
        } else {
            cancelAlarm()
            if let signal {
                signal(alarmDate)
            } else {
                showAlarm(for: alarmDate)
            }
        }
    }

    private func scheduleCheck(at date: Date) {
        guard started else { return }
        // A process timer runs only while Orbit and the Mac are awake.
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAlarm() }
        }
        timer.tolerance = 0.2
        checkTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func readLidState() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != IO_OBJECT_NULL else { return false }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString,
                                               kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool ?? false
    }

    private func showAlarm(for date: Date) {
        alarmPanel?.orderOut(nil)
        alarmSound = NSSound(named: "Glass")
        if alarmSound?.play() != true { NSSound.beep() }

        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 125),
                            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = String(localized: "Orbit Alarm")
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView:
            VStack(spacing: 10) {
                Label("Alarm", systemImage: "bell.fill")
                    .font(.headline)
                Text(date, format: .dateTime.hour().minute())
                    .font(.title2.monospacedDigit())
                Button("Dismiss") { [weak self] in
                    self?.alarmPanel?.orderOut(nil)
                    self?.alarmPanel = nil
                    self?.alarmSound?.stop()
                    self?.alarmSound = nil
                }
            }
            .frame(width: 260, height: 125)
        )
        panel.center()
        alarmPanel = panel
        panel.orderFrontRegardless()
    }

    func toggleStopwatch(at now: ContinuousClock.Instant = .now) {
        if let stopwatchStart {
            stopwatchAccumulated += stopwatchStart.duration(to: now)
            self.stopwatchStart = nil
        } else {
            stopwatchStart = now
        }
        saveStopwatch()
    }

    func resetStopwatch() {
        stopwatchStart = nil
        stopwatchAccumulated = .zero
        defaults.removeObject(forKey: Self.stopwatchKey)
    }

    private func restoreStopwatch() {
        guard let state = defaults.dictionary(forKey: Self.stopwatchKey),
              let elapsed = state["elapsedSeconds"] as? TimeInterval,
              elapsed.isFinite, elapsed >= 0 else { return }
        stopwatchAccumulated = .seconds(elapsed)
        if let runningSince = state["runningSince"] as? Date {
            stopwatchAccumulated += .seconds(max(0, Date.now.timeIntervalSince(runningSince)))
            stopwatchStart = .now
        }
    }

    private func saveStopwatch() {
        let (seconds, attoseconds) = stopwatchAccumulated.components
        let elapsed = Double(seconds) + Double(attoseconds) / 1e18
        var state: [String: Any] = ["elapsedSeconds": elapsed]
        if stopwatchStart != nil { state["runningSince"] = Date.now }
        defaults.set(state, forKey: Self.stopwatchKey)
    }

    func stopwatchReading(at now: ContinuousClock.Instant = .now) -> String {
        let elapsed = stopwatchAccumulated + (stopwatchStart?.duration(to: now) ?? .zero)
        let (seconds, attoseconds) = elapsed.components
        return String(format: "%02lld:%02lld.%01lld", seconds / 60, seconds % 60, attoseconds / 100_000_000_000_000_000)
    }
}
