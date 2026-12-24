import XCTest
import CryptoKit
import EventKit
import AppKit
import SwiftUI
import Combine
import Defaults
@testable import NotchFlow

/// The screen these use is a 14" MacBook Pro: 1710pt wide, notch 185pt wide and
/// centred, so the menu bar's left strip runs 0...762.5.
final class MenuBarClearanceTests: XCTestCase {
    @MainActor
    func testCalendarAccessMatchesEventKitBeforeOpeningSettings() {
        let manager = CalendarManager.shared
        XCTAssertEqual(manager.calendarAuthorizationStatus, EKEventStore.authorizationStatus(for: .event))
        XCTAssertEqual(manager.reminderAuthorizationStatus, EKEventStore.authorizationStatus(for: .reminder))
    }

    @MainActor
    func testEmptyCalendarDistinguishesTodayOtherDatesAndMissingAccess() {
        let today = Date.now
        XCTAssertEqual(EmptyEventsView(selectedDate: today, accessAvailable: true).message,
                       String(localized: "No events today"))
        XCTAssertEqual(EmptyEventsView(selectedDate: .distantPast, accessAvailable: true).message,
                       String(localized: "No events"))
        XCTAssertEqual(EmptyEventsView(selectedDate: today, accessAvailable: false).message,
                       String(localized: "Calendar access unavailable"))
    }

    @MainActor
    func testAlarmKeepsItsDeadlineThroughSleepRelaunchAndClosedLid() throws {
        let suite = "OrbitClockTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let deadline = Date.now.addingTimeInterval(60)
        var lidClosed = false
        var rings: [Date] = []
        let original = OrbitClock(defaults: defaults, lidIsClosed: { lidClosed }, signal: { rings.append($0) })
        original.setAlarm(deadline)
        original.willSleep()
        original.checkAlarm(now: deadline.addingTimeInterval(10))
        XCTAssertTrue(rings.isEmpty)
        XCTAssertEqual(original.alarmDate, deadline)

        lidClosed = true
        let relaunched = OrbitClock(defaults: defaults, lidIsClosed: { lidClosed }, signal: { rings.append($0) })
        XCTAssertEqual(relaunched.alarmDate, deadline)
        relaunched.checkAlarm(now: deadline)
        XCTAssertTrue(rings.isEmpty)
        XCTAssertEqual(relaunched.alarmDate, deadline)

        lidClosed = false
        relaunched.checkAlarm(now: deadline.addingTimeInterval(30))
        relaunched.checkAlarm(now: deadline.addingTimeInterval(40))
        XCTAssertEqual(rings, [deadline])
        XCTAssertNil(OrbitClock(defaults: defaults, lidIsClosed: { false }).alarmDate)
    }

    @MainActor
    func testClockNextAlarmAndStopwatchPauseResumeReset() throws {
        let suite = "OrbitClockTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 8, minute: 30)))
        let prior = morning.addingTimeInterval(-60)
        XCTAssertEqual(OrbitClock.nextAlarm(at: morning, after: prior, calendar: calendar), morning)
        XCTAssertEqual(OrbitClock.nextAlarm(at: morning, after: morning, calendar: calendar), morning.addingTimeInterval(86_400))

        let clock = OrbitClock(defaults: defaults, lidIsClosed: { false })
        let start = ContinuousClock.now
        clock.toggleStopwatch(at: start)
        clock.toggleStopwatch(at: start.advanced(by: .milliseconds(61_400)))
        XCTAssertEqual(clock.stopwatchReading(at: start.advanced(by: .seconds(90))), "01:01.4")
        clock.toggleStopwatch(at: start.advanced(by: .seconds(90)))
        XCTAssertEqual(clock.stopwatchReading(at: start.advanced(by: .seconds(92))), "01:03.4")
        clock.resetStopwatch()
        XCTAssertEqual(clock.stopwatchReading(), "00:00.0")
    }

    @MainActor
    func testStopwatchKeepsRunningAndPausedReadingsAcrossRelaunch() throws {
        let suite = "OrbitStopwatchTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let clock = OrbitClock(defaults: defaults, lidIsClosed: { false })
        let start = ContinuousClock.now
        clock.toggleStopwatch(at: start)
        clock.toggleStopwatch(at: start.advanced(by: .seconds(8)))

        let paused = OrbitClock(defaults: defaults, lidIsClosed: { false })
        XCTAssertNil(paused.stopwatchStart)
        XCTAssertEqual(paused.stopwatchReading(), "00:08.0")
        paused.toggleStopwatch()

        let running = OrbitClock(defaults: defaults, lidIsClosed: { false })
        XCTAssertNotNil(running.stopwatchStart)
        XCTAssertGreaterThanOrEqual(running.stopwatchAccumulated, .seconds(8))

        running.resetStopwatch()
        let reset = OrbitClock(defaults: defaults, lidIsClosed: { false })
        XCTAssertNil(reset.stopwatchStart)
        XCTAssertEqual(reset.stopwatchReading(), "00:00.0")
    }

    func testHomeShowsRunningClocksAndKeepsAlarmOutOfPlayingMusic() {
        XCTAssertNil(NotchHomeClock.active(timerRunning: false, stopwatchRunning: false, alarmScheduled: false, musicPlaying: true))
        XCTAssertNil(NotchHomeClock.active(timerRunning: false, stopwatchRunning: false, alarmScheduled: true, musicPlaying: true))
        XCTAssertEqual(NotchHomeClock.active(timerRunning: false, stopwatchRunning: false, alarmScheduled: true, musicPlaying: false), .alarm)
        XCTAssertEqual(NotchHomeClock.active(timerRunning: false, stopwatchRunning: true, alarmScheduled: false, musicPlaying: true), .stopwatch)
        XCTAssertEqual(NotchHomeClock.active(timerRunning: true, stopwatchRunning: false, alarmScheduled: false, musicPlaying: false), .countdown)
        XCTAssertEqual(NotchHomeClock.active(timerRunning: true, stopwatchRunning: true, alarmScheduled: true, musicPlaying: true), .countdown)
    }

    func testHomeCalendarYieldsOnlyToARunningTimerOrStopwatch() {
        XCTAssertTrue(NotchHomeClock.countdown.replacesCalendar)
        XCTAssertTrue(NotchHomeClock.stopwatch.replacesCalendar)
        XCTAssertFalse(NotchHomeClock.alarm.replacesCalendar)
        XCTAssertNil(NotchHomeClock.active(timerRunning: false, stopwatchRunning: false,
                                           alarmScheduled: false, musicPlaying: true))
    }

    @MainActor
    func testStartingAClockReturnsHomeUnlessStayOnTimerIsEnabled() {
        let coordinator = DynamicIslandViewCoordinator.shared
        let previousView = coordinator.currentView
        let previousPreference = Defaults[.stayOnTimerTabAfterStarting]
        defer {
            Defaults[.stayOnTimerTabAfterStarting] = previousPreference
            coordinator.currentView = previousView
        }

        Defaults[.stayOnTimerTabAfterStarting] = false
        coordinator.currentView = .timer
        coordinator.clockActivityDidStart()
        XCTAssertEqual(coordinator.currentView, .home)

        Defaults[.stayOnTimerTabAfterStarting] = true
        coordinator.currentView = .timer
        coordinator.clockActivityDidStart()
        XCTAssertEqual(coordinator.currentView, .timer)
    }

    func testUpdaterRequiresHTTPSFeedAndEdDSAPublicKey() {
        let publicKey = Data(repeating: 7, count: 32).base64EncodedString()
        let feed = "https://updates.example.test/orbit/appcast.xml"
        XCTAssertTrue(OrbitUpdates.hasReleaseConfiguration(["SUFeedURL": feed, "SUPublicEDKey": publicKey]))
        XCTAssertFalse(OrbitUpdates.hasReleaseConfiguration([:]))
        XCTAssertFalse(OrbitUpdates.hasReleaseConfiguration(["SUFeedURL": feed, "SUPublicEDKey": "invalid"]))
        for invalidFeed in ["", "/appcast.xml", "http://updates.example.test/appcast.xml",
                            "https://user:pass@updates.example.test/appcast.xml", "https://"] {
            XCTAssertFalse(OrbitUpdates.hasReleaseConfiguration([
                "SUFeedURL": invalidFeed, "SUPublicEDKey": publicKey
            ]))
        }
    }

    @MainActor
    func testRealMouseReconnectReservesCanvasBeforeContentAndLateBattery() async throws {
        let previousSetting = UserDefaults.standard.object(forKey: "enableSystemHUD")
        Defaults[.enableSystemHUD] = true
        defer {
            if let previousSetting { UserDefaults.standard.set(previousSetting, forKey: "enableSystemHUD") }
            else { UserDefaults.standard.removeObject(forKey: "enableSystemHUD") }
        }
        let model = BatteryStatusViewModel.shared
        let coordinator = DynamicIslandViewCoordinator.shared
        let previousExpansion = coordinator.expandingView
        defer { coordinator.expandingView = previousExpansion }
        var reservedBeforePublication = false
        let subscription = model.$activeAccessoryConnection.dropFirst().sink { event in
            if event?.address == "test-reconnect" { reservedBeforePublication = model.accessoryCanvasActive }
        }
        defer { subscription.cancel() }
        let mouse = AccessoryConnectionEvent(address: "test-reconnect", name: "Test mouse", symbol: "computermouse.fill", kind: .mouse, connected: true)
        model.presentAccessoryConnection(mouse, style: .standard, duration: 1)
        XCTAssertTrue(reservedBeforePublication)
        XCTAssertTrue(model.accessoryCanvasActive)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(coordinator.expandingView.type, .battery)
        XCTAssertTrue(coordinator.expandingView.show)
        XCTAssertEqual(coordinator.expandingView.autoHideDuration, TimeInterval.infinity)
        var resolved = mouse; resolved.main = 98
        model.updateAccessoryConnectionBattery(resolved)
        XCTAssertTrue(model.accessoryCanvasActive)
        XCTAssertEqual(coordinator.expandingView.autoHideDuration, 1)
        coordinator.expandingView.show = false
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(model.accessoryCanvasActive, "Keep canvas during the outgoing animation")
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertFalse(model.accessoryCanvasActive)
    }

    @MainActor
    func testReconnectCancelsOutgoingCanvasCleanup() async throws {
        let previousSetting = UserDefaults.standard.object(forKey: "enableSystemHUD")
        Defaults[.enableSystemHUD] = true
        defer {
            if let previousSetting { UserDefaults.standard.set(previousSetting, forKey: "enableSystemHUD") }
            else { UserDefaults.standard.removeObject(forKey: "enableSystemHUD") }
        }
        let model = BatteryStatusViewModel.shared
        let coordinator = DynamicIslandViewCoordinator.shared
        let previousExpansion = coordinator.expandingView
        defer { coordinator.expandingView = previousExpansion }
        model.presentAccessoryConnection(.mousePreview, style: .standard, duration: 5)
        try await Task.sleep(for: .milliseconds(100))
        coordinator.expandingView.show = false
        try await Task.sleep(for: .milliseconds(100))
        model.presentAccessoryConnection(.mousePreview, style: .compact, duration: 5)
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertTrue(model.accessoryCanvasActive, "The previous dismissal must not shrink a new reconnect")
        coordinator.expandingView.show = false
        try await Task.sleep(for: .milliseconds(750))
        XCTAssertFalse(model.accessoryCanvasActive)
    }

    func testShortMenuBarAirPodsBannersRequireCurrentDeviceAndEvent() {
        let now = Date()
        let size = CGSize(width: 220, height: 22)
        let event = AirPodsBannerExpectation(name: "Studio buds", aliases: ["AirPods Pro"],
            labels: ["Transparency"], expires: now.addingTimeInterval(3), isConnection: false)
        XCTAssertTrue(event.matches(owner: "com.apple.controlcenter", texts: ["Studio buds", "Transparency"], size: size, now: now))
        XCTAssertFalse(event.matches(owner: "com.apple.controlcenter", texts: ["Studio buds", "Connected"], size: size, now: now))
        XCTAssertFalse(event.matches(owner: "com.apple.controlcenter", texts: ["Other buds", "Transparency"], size: size, now: now))
        XCTAssertFalse(event.matches(owner: "com.apple.controlcenter", texts: ["AirPods Pro, Transparency"], size: size, now: now.addingTimeInterval(4)))
        XCTAssertTrue(event.matches(owner: "com.apple.MenuBarAgent", texts: ["AirPods Pro, Transparency"], size: size, now: now))
        XCTAssertFalse(event.matches(owner: "com.apple.MenuBarAgent", texts: ["AirPods Pro", "Transparency"], size: CGSize(width: 1470, height: 33), now: now))
        XCTAssertTrue(event.matches(owner: "com.apple.MenuBarAgent", texts: ["Sound, AirPods Pro, Transparency, 100%"], size: size, now: now))
        XCTAssertFalse(event.matches(owner: "other.app", texts: ["AirPods Pro, Transparency"], size: size, now: now))
        let low = AirPodsBatteryReading(address: "test", name: "Studio buds", symbol: "airpods.pro", main: 10, observedAt: now)
        XCTAssertNotNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: [low.name, "Low Battery"],
            width: size.width, height: size.height, readings: [low], labels: ["Low Battery"], now: now))
    }

    func testSmartRoutingDeduplicatesOnlyVerifiedAirPodsConnectionWindow() {
        let now = Date()
        let event = AirPodsBannerExpectation(name: "AirPods 4 (ANC)", aliases: ["Studio buds"],
            labels: ["Connected"], expires: now.addingTimeInterval(2), isConnection: true)
        let menuBarAgent = "com.apple.MenuBarAgent"
        let identifier = "smart-routing-system-banner"
        let geometry = CGSize(width: 367, height: 154)
        let labels = ["Studio buds", "Connected", "97%"]
        XCTAssertTrue(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: identifier,
            texts: labels, size: geometry, now: now))
        XCTAssertFalse(event.matches(owner: menuBarAgent, texts: labels, size: geometry, now: now),
            "The larger Smart Routing geometry is for observation only")
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: "another-window",
            texts: labels, size: geometry, now: now))
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: "com.apple.controlcenter", identifier: identifier,
            texts: labels, size: geometry, now: now))
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: identifier,
            texts: labels, size: CGSize(width: 1470, height: 154), now: now))
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: identifier,
            texts: ["Other buds", "Connected"], size: geometry, now: now))
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: identifier,
            texts: ["Studio buds", "Low Battery"], size: geometry, now: now))
        XCTAssertFalse(event.matchesSmartRoutingConnection(owner: menuBarAgent, identifier: identifier,
            texts: labels, size: geometry, now: event.expires))
    }

    @MainActor
    func testDisplayHandoffPreservesCameraHeightWhileScreenIsUnresolved() {
        XCTAssertEqual(DynamicIslandViewModel.closedHeight(32, hideOnClosed: true, safeAreaTop: nil), 32)
        XCTAssertEqual(DynamicIslandViewModel.closedHeight(32, hideOnClosed: true, safeAreaTop: 32), 32)
        XCTAssertEqual(DynamicIslandViewModel.closedHeight(25, hideOnClosed: true, safeAreaTop: 0), 0)
        XCTAssertEqual(DynamicIslandViewModel.closedHeight(25, hideOnClosed: false, safeAreaTop: 0), 25)
    }

    @MainActor
    func testAccessoryAndTimerHandoffAppearances() throws {
        let pods = AccessoryConnectionEvent.airPodsPreview
        let renderer = ImageRenderer(content: VStack(alignment: .center, spacing: 8) {
            ForEach([false, true], id: \.self) { island in
                let closed = island ? CGSize(width: 96, height: 23) : CGSize(width: 179, height: 32)
                ForEach([BatteryNotificationStyle.compact, .standard], id: \.self) { style in
                    AccessoryConnectionActivityView(event: pods, style: style, closedNotchWidth: closed.width,
                        baseHeight: closed.height, isDynamicIslandMode: island, topCornerRadius: 7)
                        .background(.black, in: island ? AnyShape(Capsule())
                            : AnyShape(NotchShape(topCornerRadius: 7, bottomCornerRadius: style == .standard ? AccessoryConnectionLayout.airPodsCornerRadius : 16)))
                }
                TimerFinishedPopup(closedSize: closed, island: island, recording: true,
                                   timerName: "Reading break", onStop: {}).background(.black)
            }
            AccessoryConnectionActivityView(event: AccessoryConnectionEvent(address: "test", name: "AirPods Pro",
                symbol: "airpods.pro", kind: .airPods, connected: false, left: 100, right: 100),
                style: .compact, closedNotchWidth: 96, baseHeight: 23,
                isDynamicIslandMode: true, topCornerRadius: 0).background(.black, in: Capsule())
            CompactIslandView(symbol: "moon.fill", title: "Focus off", tint: .purple, width: 112)
                .background(.black, in: Capsule())
        }.padding(12).background(Color.gray).environment(\.colorScheme, .dark))
        let image = try XCTUnwrap(renderer.nsImage)
        let snapshot = XCTAttachment(image: image)
        snapshot.name = "Accessory and timer handoffs"
        snapshot.lifetime = .keepAlways
        add(snapshot)
    }

    @MainActor
    func testAccessorySettingsPreviewRowsFit() throws {
        let view = NSHostingView(rootView: Form { AccessoryConnectionSettings() }.formStyle(.grouped))
        view.sizingOptions = []
        let viewport = CGRect(x: 0, y: 0, width: 490, height: 520)
        view.frame = viewport
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.bounds.size, viewport.size)
        XCTAssertFalse(view.hasAmbiguousLayout)
        // Set TEST_RUNNER_ORBIT_SETTINGS_SNAPSHOTS=1 on an interactive Mac.
        guard ProcessInfo.processInfo.environment["ORBIT_SETTINGS_SNAPSHOTS"] == "1" else { return }
        let window = NSWindow(contentRect: viewport, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let snapshot = XCTAttachment(data: try XCTUnwrap(bitmap.representation(using: .png, properties: [:])),
                                     uniformTypeIdentifier: "public.png")
        snapshot.name = "Accessory preview settings"
        snapshot.lifetime = .keepAlways
        add(snapshot)
    }

    @MainActor
    func testBriefingSettingsLayout() throws {
        let saved = Defaults[.lastWeatherBriefing]
        let enabled = Defaults[.enableWeatherBriefing]
        defer { Defaults[.lastWeatherBriefing] = saved; Defaults[.enableWeatherBriefing] = enabled }
        Defaults[.lastWeatherBriefing] = Date()
        Defaults[.enableWeatherBriefing] = true
        let view = NSHostingView(rootView: Form { NotchBriefingSettings() }.formStyle(.grouped))
        view.sizingOptions = []
        let viewport = CGRect(x: 0, y: 0, width: 500, height: 660)
        view.frame = viewport
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(view.bounds.size, viewport.size)
        XCTAssertFalse(view.hasAmbiguousLayout)
        // Set TEST_RUNNER_ORBIT_SETTINGS_SNAPSHOTS=1 on an interactive Mac.
        guard ProcessInfo.processInfo.environment["ORBIT_SETTINGS_SNAPSHOTS"] == "1" else { return }
        let window = NSWindow(contentRect: viewport, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        defer { window.contentView = nil }
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let snapshot = XCTAttachment(data: try XCTUnwrap(bitmap.representation(using: .png, properties: [:])),
                                     uniformTypeIdentifier: "public.png")
        snapshot.name = "Briefing settings"
        snapshot.lifetime = .keepAlways
        add(snapshot)
    }

    func testSnapRequiresEntryIntoRestingNotch() {
        let notch = CGRect(x: 645.5, y: 924, width: 179, height: 32)
        for point in [CGPoint(x: 735, y: 923), CGPoint(x: 640, y: 940), CGPoint(x: 830, y: 940), CGPoint(x: 500, y: 900)] {
            XCTAssertFalse(WindowSnapManager.shouldShowDragCue(at: point, activationFrame: notch, presentedFrame: nil))
        }
        XCTAssertTrue(WindowSnapManager.shouldShowDragCue(at: CGPoint(x: 735, y: 925), activationFrame: notch, presentedFrame: nil))
    }

    func testSnapPillUsesItsOwnSmallBoundsOnOffsetDisplay() {
        let pill = CGRect(x: -615.5, y: 1463, width: 96, height: 25)
        XCTAssertTrue(WindowSnapManager.shouldShowDragCue(at: CGPoint(x: -567, y: 1470), activationFrame: pill, presentedFrame: nil))
        for point in [CGPoint(x: -567, y: 1462), CGPoint(x: -620, y: 1470), CGPoint(x: -567, y: 1490)] {
            XCTAssertFalse(WindowSnapManager.shouldShowDragCue(at: point, activationFrame: pill, presentedFrame: nil))
        }
    }

    func testSnapChooserRemainsReachableOnlyAfterOpening() {
        let notch = CGRect(x: 645.5, y: 924, width: 179, height: 32)
        let panel = CGRect(x: 555, y: 834, width: 360, height: 122)
        let tile = CGPoint(x: 580, y: 875)
        XCTAssertFalse(WindowSnapManager.shouldShowDragCue(at: tile, activationFrame: notch, presentedFrame: nil))
        XCTAssertTrue(WindowSnapManager.shouldShowDragCue(at: tile, activationFrame: notch, presentedFrame: panel))
        XCTAssertEqual(WindowSnapManager.selection(at: tile, panelFrame: CGRect(x: 555, y: 834, width: 360, height: 90)), .left)
        XCTAssertTrue(WindowSnapManager.shouldShowDragCue(at: CGPoint(x: 550, y: 875), activationFrame: notch, presentedFrame: panel))
        XCTAssertFalse(WindowSnapManager.shouldShowDragCue(at: CGPoint(x: 530, y: 875), activationFrame: notch, presentedFrame: panel))
        XCTAssertFalse(WindowSnapManager.shouldShowDragCue(at: CGPoint(x: 735, y: 810), activationFrame: notch, presentedFrame: panel))
    }

    @MainActor
    func testCameraPreviewLayersHaveIndependentOwnership() {
        let first = CameraPreviewLayerView.Coordinator()
        let second = CameraPreviewLayerView.Coordinator()
        XCTAssertFalse(first.layer === second.layer)
    }

    func testStatsDemandAcrossDisplaysIsOrderIndependent() {
        let main = UUID(), sidecar = UUID()
        for sidecarFirst in [true, false] {
            var demand = StatsDisplayDemand()
            if sidecarFirst { demand.update(sidecar, isOpen: true, isStats: true) }
            demand.update(main, isOpen: false, isStats: true)
            if !sidecarFirst { demand.update(sidecar, isOpen: true, isStats: true) }
            XCTAssertTrue(demand.needsStats)
            demand.update(main, isOpen: true, isStats: false)
            XCTAssertTrue(demand.needsStats)
            demand.remove(main)
            XCTAssertTrue(demand.needsStats)
            demand.update(main, isOpen: true, isStats: true)
            demand.remove(sidecar)
            XCTAssertTrue(demand.needsStats)
            demand.update(main, isOpen: false, isStats: true)
            XCTAssertFalse(demand.needsStats)
            XCTAssertFalse(demand.anyOpen)
        }
    }

    func testNotchClipStaysInsideFrameDuringBluetoothCardHandoff() {
        for height in [1.0, 8, 16, 25, 32, 40, 60, 120, 200] {
            for width in [16.0, 96, 179, 400, 640] {
                for top in [0.0, 7, 19, 40] {
                    for bottom in [0.0, 16, 32, 40, 80] {
                        let rect = CGRect(x: 11, y: 13, width: width, height: height)
                        let bounds = NotchShape(topCornerRadius: top, bottomCornerRadius: bottom).path(in: rect).boundingRect
                        XCTAssertGreaterThanOrEqual(bounds.minX, rect.minX - 0.001)
                        XCTAssertGreaterThanOrEqual(bounds.minY, rect.minY - 0.001)
                        XCTAssertLessThanOrEqual(bounds.maxX, rect.maxX + 0.001)
                        XCTAssertLessThanOrEqual(bounds.maxY, rect.maxY + 0.001)
                    }
                }
            }
        }
    }

    func testIslandMusicDetailsStayWithinMeasuredBudget() {
        XCTAssertEqual(CompactIslandMetrics.musicWidth(measuredTitle: 0, visualizerWidth: 16), 148)
        XCTAssertEqual(CompactIslandMetrics.musicWidth(measuredTitle: 1000, visualizerWidth: 48), 280)
        for width in [16.0, 24, 48] {
            let measured = CompactIslandMetrics.musicWidth(measuredTitle: 80, visualizerWidth: width)
            XCTAssertGreaterThanOrEqual(measured, 80 + 14 + 24 + 24 + width)
        }
    }

    func testCompactIslandDoesNotInheritCameraLaneAndKeepsTopAnchor() {
        XCTAssertEqual(CompactIslandMetrics.idleSize, CGSize(width: 96, height: 25))
        for menuBarHeight: CGFloat in [23, 24, 28, 33.5, 38] {
            let size = CompactIslandMetrics.idleSize(menuBarHeight: menuBarHeight)
            let top = CompactIslandMetrics.topInset(menuBarHeight: menuBarHeight, gap: 0)
            XCTAssertEqual(top, menuBarHeight - size.height - top, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(top, 1)
        }
        for digits in [4, 5, 7, 9, 12] {
            XCTAssertGreaterThanOrEqual(CompactIslandMetrics.timerWidth(characterCount: digits), CGFloat(digits) * 10 + 60)
        }
        XCTAssertEqual(CompactIslandMetrics.topInset(menuBarHeight: 24, gap: 0), 1)
        XCTAssertEqual(CompactIslandMetrics.topInset(menuBarHeight: 24, gap: -4), 1)
        XCTAssertEqual(CompactIslandMetrics.topInset(menuBarHeight: 0, gap: 0), 1)
        XCTAssertEqual(CompactIslandMetrics.topInset(menuBarHeight: 24, gap: .nan), 1)
        // Open/closed state is deliberately absent from vertical placement.
    }

    @MainActor
    func testCalibratedCompactIslandRendersWithoutClipping() throws {
        let height = CompactIslandMetrics.idleSize(menuBarHeight: 24).height
        let listeningModes: [AirPodsListeningMode] = [.noiseCancellation, .transparency, .adaptive, .conversationAwareness, .off]
        let cases = [
            CompactIslandView(symbol: "timer", title: "", trailing: "59:59", tint: .green,
                              ringProgress: 0.4, width: 134, height: height),
            CompactIslandView(symbol: "record.circle", title: "", trailing: "123:45:00", tint: .red,
                              width: 174, height: height),
            CompactIslandView(symbol: "music.note", title: "Artist · A long title", width: 175, height: height),
            CompactIslandView(symbol: "", title: "",
                              systemControl: IslandSystemControl(type: .brightness, value: 1),
                              width: 220, height: 34)
        ] + listeningModes.map { mode in
            CompactIslandView(symbol: "", title: "", listeningMode: mode, width: 184, height: height)
        }
        XCTAssertEqual(Set(listeningModes.map(\.activitySymbol)).count, 5)
        for mode in listeningModes {
            XCTAssertNotNil(NSImage(systemSymbolName: mode.activitySymbol, accessibilityDescription: nil))
            XCTAssertEqual(AirPodsListeningMode.fromHUDSymbol(mode.sfSymbol), mode)
        }
        for view in cases {
            func render(radius: CGFloat) throws -> NSBitmapImageRep {
                let renderer = ImageRenderer(content: view.background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: radius)))
                renderer.scale = 2
                let tiff = try XCTUnwrap(renderer.nsImage?.tiffRepresentation)
                return try XCTUnwrap(NSBitmapImageRep(data: tiff))
            }
            let raw = try render(radius: 0)
            let clipped = try render(radius: view.height / 2)
            XCTAssertEqual(clipped.pixelsHigh, Int(view.height * 2))
            XCTAssertEqual(clipped.pixelsWide, Int(view.width * 2))
            var clippedForeground = 0
            for y in 0..<raw.pixelsHigh {
                for x in 0..<raw.pixelsWide {
                    guard let color = raw.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                          color.alphaComponent > 0.9,
                          max(color.redComponent, color.greenComponent, color.blueComponent) > 0.3 else { continue }
                    if (clipped.colorAt(x: x, y: y)?.alphaComponent ?? 0) < 0.9 {
                        clippedForeground += 1
                    }
                }
            }
            XCTAssertEqual(clippedForeground, 0)
        }
    }

    func testSavedWidgetColourSurvivesSortingAndLegacySnapshotDecoding() throws {
        let now = Date()
        let a = OrbitBatteryDevice(id: "a", name: "Phone", symbol: "iphone", level: 80, charging: false,
            connected: true, observedAt: now, detail: "", widgetAccent: "mint")
        let b = OrbitBatteryDevice(id: "b", name: "Mac", symbol: "laptopcomputer", level: 20, charging: false,
            connected: true, observedAt: now, detail: "", widgetAccent: "peach")
        let snapshot = OrbitBatterySnapshot(writtenAt: now, devices: [a, b])
        let sorted = snapshot.selected(ids: [], at: now)
        XCTAssertEqual(sorted.map(\.id), ["b", "a"])
        XCTAssertEqual(sorted.map(\.widgetAccent), ["peach", "mint"])
        let data = try JSONEncoder().encode(a)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "widgetAccent")
        let legacy = try JSONDecoder().decode(OrbitBatteryDevice.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.widgetAccent)
        XCTAssertEqual(legacy.id, "a")
    }

    func testTimerRecoverySurvivesSleepPauseAndExpiry() throws {
        let now = Date(timeIntervalSince1970: 1000)
        var state = TimerRecoveryState(name: "Trial", duration: 120, pausedRemaining: 120,
            paused: false, deadline: now.addingTimeInterval(120), presetID: nil)
        XCTAssertTrue(state.isValid)
        XCTAssertEqual(state.remaining(at: now.addingTimeInterval(50)), 70)
        XCTAssertEqual(state.remaining(at: now.addingTimeInterval(3600)), 0)
        state.paused = true; state.pausedRemaining = 42; state.deadline = nil
        XCTAssertEqual(state.remaining(at: now.addingTimeInterval(3600)), 42)
        let decoded = try JSONDecoder().decode(TimerRecoveryState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded.remaining(at: now), 42)
        state.duration = -1
        XCTAssertFalse(state.isValid)
    }

    func testHoverDoesNotActivateBelowOrBesideVisibleSurface() {
        let frame = ClosedSurfaceHoverGeometry.frame(screenFrame: CGRect(x: 0, y: 0, width: 1470, height: 956),
            fallbackSize: CGSize(width: 203, height: 38), renderedSize: CGSize(width: 179, height: 32))
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(CGPoint(x: frame.midX, y: frame.minY - 1), in: frame))
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(CGPoint(x: frame.minX - 1, y: frame.midY), in: frame))
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(CGPoint(x: frame.midX, y: frame.midY), in: frame))
    }

    @MainActor
    func testOrbitManualTimerLifecycleAfterClockRemoval() {
        let manager = TimerManager.shared
        XCTAssertFalse(manager.isTimerActive)
        defer { manager.forceStopTimer() }
        manager.startTimer(duration: 60, name: "Manual lifecycle test")
        XCTAssertEqual(manager.activeSource, .manual)
        XCTAssertTrue(manager.isTimerActive)
        XCTAssertEqual(manager.remainingTime, 60)
        XCTAssertTrue(manager.allowsManualInteraction)
        let firstSession = manager.activeSessionID
        manager.pauseTimer()
        XCTAssertTrue(manager.isPaused)
        XCTAssertEqual(manager.remainingTime, 60)
        manager.resumeTimer()
        XCTAssertFalse(manager.isPaused)
        XCTAssertEqual(manager.activeSessionID, firstSession)
        manager.startTimer(duration: 90, name: "Replacement lifecycle test")
        XCTAssertNotEqual(manager.activeSessionID, firstSession)
        XCTAssertEqual(manager.remainingTime, 90)
        manager.stopTimer()
        XCTAssertFalse(manager.isTimerActive)
        XCTAssertEqual(manager.activeSource, .none)
        XCTAssertEqual(manager.remainingTime, 0)
    }

    func testMusicTimerKeepsItsPairingWhenPaused() {
        for playing in [true, false] {
            XCTAssertTrue(hasActiveClosedMusicSnapshot(isPlaying: playing, isPlayerIdle: !playing,
                hasMusicMetadata: true, recordingIndicatorVisible: false, keepsPausedTimerPairing: true))
        }
        XCTAssertFalse(hasActiveClosedMusicSnapshot(isPlaying: false, isPlayerIdle: true,
            hasMusicMetadata: false, recordingIndicatorVisible: false, keepsPausedTimerPairing: true))
        XCTAssertFalse(hasActiveClosedMusicSnapshot(isPlaying: false, isPlayerIdle: true,
            hasMusicMetadata: true, recordingIndicatorVisible: true, keepsPausedTimerPairing: true))
    }

    func testMusicTimerClearsPhysicalCameraWithCompactWings() {
        for cameraWidth: CGFloat in [160, 179, 205, 240] {
            for time in ["0:09", "59:59", "1:00:00", "1:30:00", "10:00:00", "-1:00:00"] {
                for hasRing in [false, true] {
                    let artwork: CGFloat = 20
                    let right = TimerSupplementMetrics.compactCountdownWingWidth(text: time, hasRing: hasRing)
                    let wings = TimerSupplementMetrics.CameraWings(artwork: artwork, countdown: right)
                    let leftEdge = wings.offset - (wings.leading + cameraWidth + right) / 2
                    let rightEdge = leftEdge + wings.leading + cameraWidth + right
                    XCTAssertEqual(leftEdge + wings.leading, -cameraWidth / 2, accuracy: 0.001)
                    XCTAssertEqual(leftEdge + artwork, -cameraWidth / 2 - 6, accuracy: 0.001)
                    let firstContent = rightEdge - TimerSupplementMetrics.countdownTextWidth(for: time) - 2 - (hasRing ? 38 : 0)
                    XCTAssertEqual(firstContent, cameraWidth / 2 + 6, accuracy: 0.001)
                    XCTAssertLessThan(right, TimerSupplementMetrics.countdownWingWidth(base: artwork, text: time, hasRing: hasRing))
                }
            }
        }
    }

    func testTimerCountdownWidthFitsRenderedTextWithoutDuplicateReserve() {
        XCTAssertEqual(TimerWingGeometry.countdownWidth(measured: 31), 31)
        XCTAssertEqual(TimerWingGeometry.countdownWidth(measured: 40), 40)
        XCTAssertEqual(TimerWingGeometry.countdownWidth(measured: 80), 80)
        XCTAssertEqual(TimerWingGeometry.countdownWidth(measured: 31.25), 32)
        for width: CGFloat in [0, 31, 31.25, 40, 80, 120] {
            XCTAssertGreaterThanOrEqual(TimerWingGeometry.countdownWidth(measured: width), width)
        }
    }

    @MainActor
    func testNotchResizesKeepTheSameTopEdgeAcrossOffsetDisplays() {
        let physical = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let sidecar = CGRect(x: -1135, y: 420, width: 1135, height: 789)
        for (screen, bleed) in [(physical, CGFloat(4)), (sidecar, CGFloat(0))] {
            let frames = [CGSize(width: 244, height: 36), CGSize(width: 640, height: 252),
                          CGSize(width: 435, height: 138), CGSize(width: 220, height: 34)]
                .map { DynamicIslandWindow.anchoredFrame(size: $0, screenFrame: screen, topBleed: bleed) }
            for frame in frames {
                XCTAssertEqual(frame.maxY, screen.maxY + bleed)
                XCTAssertEqual(frame.midX, screen.midX, accuracy: 0.5)
            }
        }
    }

    func testBriefingCoexistsWithRecordingButYieldsToAccessoryPopup() {
        XCTAssertTrue(BriefingSchedule.permitsExpansion(show: true, type: .recording))
        XCTAssertFalse(BriefingSchedule.permitsExpansion(show: true, type: .battery))
        XCTAssertTrue(BriefingSchedule.permitsExpansion(show: false, type: .battery))
    }

    func testBriefingHoverUsesCompactEntryAndRetainsExpandedBody() {
        let sidecar = CGRect(x: -1180, y: 200, width: 1180, height: 800)
        let compact = BriefingSchedule.hoverFrame(screen: sidecar,
            surface: CGSize(width: 200, height: 30), inset: 2, expanded: false)
        let expanded = BriefingSchedule.hoverFrame(screen: sidecar,
            surface: CGSize(width: 360, height: 164), inset: 2, expanded: true)
        let below = CGPoint(x: sidecar.midX, y: sidecar.maxY - 80)
        XCTAssertFalse(compact.contains(below))
        XCTAssertTrue(expanded.contains(below))
        XCTAssertEqual(compact.maxY, sidecar.maxY - 2)
        XCTAssertFalse(expanded.contains(CGPoint(x: sidecar.midX, y: sidecar.maxY + 1)))
    }

    @MainActor
    func testBriefingMotionAcrossActivitiesAndDisplayStyles() async throws {
        enum Phase { case weather, weatherDetail, morning, morningDetail, music, timer, pods }
        final class State: ObservableObject {
            @Published var phase = Phase.music
            var animated: Bool?
        }
        struct Fixture: View {
            @ObservedObject var state: State
            let reduced: Bool
            let island: Bool
            let weather: NotchBriefing
            let morning: NotchBriefing
            var body: some View {
                let closed = island ? CGSize(width: 96, height: 25) : CGSize(width: 179, height: 32)
                let phase = state.phase
                let isWeather = phase == .weather || phase == .weatherDetail
                let isMorning = phase == .morning || phase == .morningDetail
                let detail = phase == .morningDetail || phase == .weatherDetail
                return ZStack(alignment: .top) {
                    if isWeather || isMorning {
                        NotchBriefingView(report: isWeather ? weather : morning, closed: closed, island: island,
                                          detailed: detail, recording: false)
                    } else if phase == .timer {
                        TimerFinishedPopup(closedSize: closed, island: island, recording: false, timerName: "Test", onStop: {})
                    } else if phase == .pods {
                        AccessoryConnectionActivityView(event: .airPodsPreview, style: .standard,
                            closedNotchWidth: closed.width, baseHeight: closed.height, isDynamicIslandMode: island, topCornerRadius: 7)
                    } else {
                        Image(systemName: "music.note").frame(width: island ? 148 : closed.width + 80, height: closed.height)
                    }
                }
                .background(.black)
                .transaction(value: phase) { state.animated = $0.animation != nil }
                .modifier(BriefingMotion(reduced: reduced, visible: isWeather || isMorning, detailed: detail))
            }
        }
        let weather = NotchBriefing.weather(.init(temperatureText: "14°", symbolName: "sun.max.fill", description: "Clear",
            locationName: nil, charging: nil, bluetooth: nil, battery: nil, showsLocation: false, airQuality: nil,
            widgetStyle: .inline, showsChargingPercentage: false, temperatureInfo: nil, usesGaugeTint: false, sunCycle: nil, showsSunrise: false))
        let morning = NotchBriefing.morning(.init(items: [], calendarAvailable: true, remindersAvailable: true, battery: 76, charging: false))
        for island in [false, true] {
            for reduced in [false, true] {
                let state = State()
                let host = NSHostingView(rootView: Fixture(state: state, reduced: reduced, island: island, weather: weather, morning: morning))
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 640, height: 250),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                defer { window.contentView = nil }
                for phase: Phase in [.weather, .weatherDetail, .weather, .music, .morning, .morningDetail, .timer, .weather, .pods, .timer] {
                    let ordinarySwap = state.phase == .pods && phase == .timer
                    state.animated = nil
                    state.phase = phase
                    try await Task.sleep(for: .milliseconds(35))
                    host.layoutSubtreeIfNeeded()
                    XCTAssertEqual(state.animated, !reduced && !ordinarySwap, "phase \(phase), island \(island), reduced \(reduced)")
                }
            }
        }
    }

    @MainActor
    func testWeatherInterruptedBySleepOrActivityRemainsDueUntilRead() async throws {
        let oldDuration = Defaults[.briefingGlanceSeconds]
        Defaults[.briefingGlanceSeconds] = 6
        defer { Defaults[.briefingGlanceSeconds] = oldDuration }
        let previous = Defaults[.lastWeatherBriefing]
        defer { Defaults[.lastWeatherBriefing] = previous }
        Defaults[.lastWeatherBriefing] = nil
        let manager = NotchBriefingManager()
        let panel = ObjectIdentifier(manager)
        let snapshot = LockScreenWeatherSnapshot(temperatureText: "14°", symbolName: "sun.max.fill",
            description: "Clear sky", locationName: nil, charging: nil, bluetooth: nil, battery: nil,
            showsLocation: false, airQuality: nil, widgetStyle: .inline, showsChargingPercentage: false,
            temperatureInfo: nil, usesGaugeTint: false, sunCycle: nil, showsSunrise: false)
        let weather = NotchBriefing.weather(snapshot)
        let started = Date()
        manager.setEligibility(true, panel: panel)
        manager.present(weather, scheduledWeather: true)
        manager.setVisible(weather, panel: panel)
        manager.suspend(for: NSWorkspace.screensDidSleepNotification)
        manager.suspend(for: NSWorkspace.willSleepNotification)
        manager.resume(from: NSWorkspace.willSleepNotification)
        manager.finishGlance(started: started)
        XCTAssertNil(manager.report)
        XCTAssertNil(Defaults[.lastWeatherBriefing])
        manager.resume(from: NSWorkspace.screensDidSleepNotification)
        manager.present(weather, scheduledWeather: true)
        manager.setVisible(weather, panel: panel)
        try await Task.sleep(for: .seconds(3.2))
        manager.setEligibility(false, panel: panel)
        XCTAssertNil(Defaults[.lastWeatherBriefing])
        manager.setEligibility(true, panel: panel)
        manager.present(weather, scheduledWeather: true)
        manager.finishGlance(started: started)
        XCTAssertNil(Defaults[.lastWeatherBriefing])
        manager.setVisible(weather, panel: panel)
        manager.setHover(true, panel: panel)
        try await Task.sleep(for: .seconds(3.2))
        XCTAssertNil(Defaults[.lastWeatherBriefing], "The interrupted report's original deadline must not finish the retry")
        try await Task.sleep(for: .seconds(3.2))
        XCTAssertGreaterThan(try XCTUnwrap(Defaults[.lastWeatherBriefing]), started)
        XCTAssertNotNil(manager.report)
        manager.setHover(false, panel: panel)
        XCTAssertNil(manager.report)

        let image = ImageRenderer(content: VStack {
            ForEach([false, true], id: \.self) { island in
                ForEach([false, true], id: \.self) { detailed in
                    NotchBriefingView(report: weather, closed: island ? CGSize(width: 96, height: 24) : CGSize(width: 179, height: 32),
                                      island: island, detailed: detailed, recording: false).background(.black)
                }
            }
        }.padding().environment(\.colorScheme, .dark))
        let attachment = XCTAttachment(image: try XCTUnwrap(image.nsImage))
        attachment.name = "Weather briefings"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testWeatherTemperatureRoundsWithoutDisplayingNegativeZero() {
        XCTAssertEqual(NotchBriefing.temperature(-0.2), "0°")
        XCTAssertEqual(NotchBriefing.temperature(-12), "-12°")
        XCTAssertEqual(NotchBriefing.temperature(.nan), "—")
    }

    func testRecordingWidthGrowsOnlyForLongerReadouts() {
        let short = RecordingTimeDisplay.text(elapsed: 3599)
        let long = RecordingTimeDisplay.text(elapsed: 3600)
        XCTAssertEqual(short, "59:59")
        XCTAssertEqual(long, "1:00:00")
        XCTAssertEqual(RecordingTimeDisplay.compactWingWidth(characterCount: short.count), 48)
        XCTAssertEqual(RecordingTimeDisplay.compactWingWidth(characterCount: long.count), 56)
    }

    func testWeatherIntervalIsMeasuredFromTheLastShownReport() {
        let shown = Date(timeIntervalSinceReferenceDate: 900_000)
        XCTAssertTrue(BriefingSchedule.weatherIsDue(now: shown, lastShown: nil, minutes: 60))
        XCTAssertFalse(BriefingSchedule.weatherIsDue(now: shown.addingTimeInterval(599), lastShown: shown, minutes: 10))
        XCTAssertTrue(BriefingSchedule.weatherIsDue(now: shown.addingTimeInterval(600), lastShown: shown, minutes: 10))
        XCTAssertFalse(BriefingSchedule.weatherIsDue(now: shown.addingTimeInterval(600), lastShown: shown, minutes: 60))
        XCTAssertEqual(BriefingSchedule.glanceDuration, 10)
    }

    func testMorningSummaryRunsOncePerLocalDayAndCatchesUpBeforeNoon() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        func time(_ day: Int, _ hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)))
        }
        let yesterday = try time(7, 9)
        let before = try time(8, 7)
        let morning = try time(8, 9)
        let noon = try time(8, 12)
        XCTAssertFalse(BriefingSchedule.morningIsDue(now: before, lastShown: yesterday, minutesAfterMidnight: 480, calendar: calendar))
        XCTAssertTrue(BriefingSchedule.morningIsDue(now: morning, lastShown: yesterday, minutesAfterMidnight: 480, calendar: calendar))
        XCTAssertFalse(BriefingSchedule.morningIsDue(now: morning, lastShown: morning, minutesAfterMidnight: 480, calendar: calendar))
        XCTAssertFalse(BriefingSchedule.morningIsDue(now: noon, lastShown: nil, minutesAfterMidnight: 480, calendar: calendar))
    }

    func testKeyboardBacklightOnlyAnnouncesOnOffTransitions() {
        XCTAssertFalse(KeyboardBacklightState.changed(from: nil, to: 0.5))
        XCTAssertFalse(KeyboardBacklightState.changed(from: 0.05, to: 0.9))
        XCTAssertTrue(KeyboardBacklightState.changed(from: 0, to: 0.02))
        XCTAssertTrue(KeyboardBacklightState.changed(from: 0.02, to: 0))
        let control = IslandSystemControl(type: .backlight, value: 0.02)
        XCTAssertEqual(control?.readout, "On")
        XCTAssertEqual(control?.showsMeter, false)
    }

    func testSystemControlReadoutsStayAccurateAtLimitsAndWhenMuted() throws {
        let silent = try XCTUnwrap(IslandSystemControl(type: .volume, value: 0, headphones: true))
        XCTAssertEqual(silent.symbol, "speaker.slash.fill")
        XCTAssertEqual(silent.readout, "0%")
        let headphones = try XCTUnwrap(IslandSystemControl(type: .volume, value: 0.55, headphones: true))
        XCTAssertEqual(headphones.symbol, "headphones")
        XCTAssertEqual(headphones.readout, "55%")
        let bright = try XCTUnwrap(IslandSystemControl(type: .brightness, value: 1.1))
        XCTAssertEqual(bright.readout, "100%")
        let backlight = try XCTUnwrap(IslandSystemControl(type: .backlight, value: .nan))
        XCTAssertEqual(backlight.value, 0)
        XCTAssertEqual(backlight.readout, "Off")
        let mic = try XCTUnwrap(IslandSystemControl(type: .mic, value: 0))
        XCTAssertTrue(mic.isMicrophone)
        XCTAssertEqual(mic.symbol, "mic.slash.fill")
        XCTAssertEqual(mic.readout, "Muted")
        XCTAssertEqual(IslandSystemControl(type: .mic, value: 1)?.readout, "Unmuted")
        XCTAssertNil(IslandSystemControl(type: .bluetoothAudio, value: 0.55))
    }

    func testCalendarCountdownTakesPrecedenceOverBackgroundRecordingLayout() {
        for reminderVisible in [false, true] {
            let layout = makeRecordingHUDLayout(notchState: .closed,
                screenRecordingDetectionEnabled: true, showRecordingIndicator: true,
                hideOnClosed: false, isRecording: true, closedMusicPairingEligible: false,
                recordingControlMode: .withStopButton, canStopFromHUD: true,
                recordingHoverStyle: .default, expanded: true,
                foregroundReminderActive: reminderVisible)
            XCTAssertEqual(layout.showsDefaultExpansion, !reminderVisible)
            XCTAssertEqual(layout.size(closedNotchSize: CGSize(width: 179, height: 32),
                effectiveClosedNotchHeight: 32) == nil, reminderVisible)
        }
    }

    func testActiveTimerCannotBeConstrainedByBackgroundRecordingWidth() {
        for state in [false, true] {
            let layout = makeRecordingHUDLayout(notchState: .closed,
                screenRecordingDetectionEnabled: true, showRecordingIndicator: true,
                hideOnClosed: false, isRecording: true, closedMusicPairingEligible: false,
                recordingControlMode: .withStopButton, canStopFromHUD: true,
                recordingHoverStyle: .default, expanded: false, foregroundTimerActive: state)
            XCTAssertEqual(layout.isVisible, !state)
            XCTAssertEqual(layout.size(closedNotchSize: CGSize(width: 179, height: 32),
                effectiveClosedNotchHeight: 32) == nil, state)
        }
    }

    func testFinishedTimerPopupKeepsCameraLaneAndCompactContent() {
        for closed in [CGSize(width: 179, height: 32), CGSize(width: 185, height: 30)] {
            let size = TimerFinishedPopup.size(closed: closed)
            XCTAssertGreaterThanOrEqual(size.width, closed.width)
            XCTAssertEqual(size.height - closed.height, 68)
            XCTAssertLessThan(size.width, 400)
            XCTAssertLessThan(size.height, 110)
        }
    }

    @MainActor
    func testIdleMousePollingDoesNotRepublishUnchangedSnapshotsAndKeepsRealUpdates() {
        let manager = AccessoryConnectionManager() // No polling/hardware starts in init.
        var changes = 0
        let subscription = manager.$connectedMice.dropFirst().sink { _ in changes += 1 }
        var first = AccessoryConnectionEvent(address: "A", name: "Mouse", symbol: "computermouse.fill", kind: .mouse,
            connected: true, main: nil)
        let second = AccessoryConnectionEvent(address: "B", name: "Mouse", symbol: "computermouse.fill", kind: .mouse,
            connected: true, main: 80)
        for index in 0..<10_000 {
            manager.updateConnectedMice(index.isMultiple(of: 2) ? [first, second] : [second, first])
        }
        XCTAssertEqual(changes, 1, "Stable one-second polls must not rebuild Settings or change equal-name ordering")
        XCTAssertEqual(manager.connectedMice.map(\.address), ["A", "B"])
        first.main = 0 // Late measured zero is still a real reading.
        manager.updateConnectedMice([second, first])
        XCTAssertEqual(changes, 2)
        XCTAssertEqual(manager.connectedMice.first?.main, 0)
        manager.updateConnectedMice([second])
        XCTAssertEqual(changes, 3, "A real disconnection must still publish immediately")
        manager.updateConnectedMice([])
        manager.updateConnectedMice([])
        XCTAssertEqual(changes, 4)
        withExtendedLifetime(subscription) {}
    }

    @MainActor
    func testClosedSettingsReleasesHostingGraphAndKeepsNavigation() async {
        let navigation = SettingsNavigationState()
        navigation.selectedTabID = "devices"
        navigation.searchText = "mouse"
        let controller = SettingsWindowController(navigationState: navigation)
        weak var oldHost: NSView?
        autoreleasepool {
            controller.prepareSettingsContent()
            oldHost = controller.window?.contentView?.subviews.first
            XCTAssertNotNil(oldHost)
            controller.releaseSettingsContent()
        }
        for _ in 0..<10 {
            if oldHost == nil { break }
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(oldHost, "A closed Settings window must release its tasks and subscriptions with the hosting graph")
        controller.prepareSettingsContent()
        XCTAssertEqual(navigation.selectedTabID, "devices")
        XCTAssertEqual(navigation.searchText, "mouse")
        XCTAssertNotNil(controller.window?.contentView)
        controller.releaseSettingsContent()
    }

    @MainActor
    func testRepeatedSettingsLifetimesDoNotKeepEarlierHostingViews() async {
        let navigation = SettingsNavigationState()
        navigation.selectedTabID = "about"
        let controller = SettingsWindowController(navigationState: navigation)
        let hosts = NSHashTable<NSView>.weakObjects()
        for _ in 0..<20 {
            autoreleasepool {
                controller.prepareSettingsContent()
                if let host = controller.window?.contentView?.subviews.first { hosts.add(host) }
                controller.releaseSettingsContent()
            }
        }
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(hosts.allObjects.count, 0, "Each close must release the prior graph, rather than accumulating hidden forms")
    }

    func testAirPodsWarningsIdentifyLowerSideAndGroupWithinFivePoints() {
        var reading = AirPodsBatteryReading(address: "AA", name: "AirPods", symbol: "airpods", left: 15, right: 50, main: nil, observedAt: Date())
        XCTAssertEqual(reading.lowSide, .left)
        XCTAssertEqual(reading.lowSide.compactTitle, "Left AirPod")
        reading.left = 50; reading.right = 10
        XCTAssertEqual(reading.lowSide, .right)
        reading.left = 15; reading.right = 20
        XCTAssertEqual(reading.lowSide, .together)
        reading.right = 21
        XCTAssertEqual(reading.lowSide, .left)
        reading.leftCharging = true
        XCTAssertEqual(reading.lowSide, .right)
        reading.left = nil; reading.right = nil; reading.main = 10
        XCTAssertEqual(reading.lowSide, .device)
    }
    func testAirPodsWarningPreviewPreservesTheRealEarbudImbalance() {
        let reading = AirPodsBatteryReading(address: "AA", name: "AirPods", symbol: "airpods", left: 90, right: 50, main: nil, observedAt: Date())
        let preview = reading.previewing(level: 10)
        XCTAssertEqual(preview.left, 50); XCTAssertEqual(preview.right, 10)
        XCTAssertEqual(preview.lowSide, .right)
        XCTAssertEqual(reading.left, 90); XCTAssertEqual(reading.right, 50)
        let maxReading = AirPodsBatteryReading(address: "BB", name: "AirPods Max", symbol: "airpodsmax", left: nil, right: nil, main: 60, observedAt: Date())
        XCTAssertEqual(maxReading.previewing(level: 5).main, 5)
        XCTAssertNil(maxReading.previewing(level: 5).left)
    }
    func testAirPodsWarningMigrationPreservesCustomizedSettings() {
        let warnings = AirPodsWarningConfiguration.initial(threshold: 18, duration: 7, style: .standard, sound: false)
        XCTAssertEqual(warnings.count, 1)
        XCTAssertEqual(warnings.first?.percentage, 18)
        XCTAssertEqual(warnings.first?.duration, 7)
        XCTAssertEqual(warnings.first?.presentation, .expanded)
        XCTAssertEqual(warnings.first?.sound, false)
    }
    func testAirPodsWarningListRejectsScreenGlowAndDuplicateThresholds() {
        let warnings = AirPodsWarningConfiguration.normalized([
            LowBatteryWarning(percentage: 5, duration: 100, presentation: .critical),
            LowBatteryWarning(percentage: 5), LowBatteryWarning(percentage: 0),
            LowBatteryWarning(percentage: 10, enabled: false)])
        XCTAssertEqual(warnings.count, 1)
        XCTAssertEqual(warnings.first?.presentation, .expanded)
        XCTAssertEqual(warnings.first?.duration, 60)
    }
    func testMultipleAirPodsWarningsFireOnceAndSkipHigherLevelsOnLargeDrop() throws {
        let now = Date()
        let warnings = [LowBatteryWarning(percentage: 20), LowBatteryWarning(percentage: 10), LowBatteryWarning(percentage: 5)]
        var tracker = AirPodsBatteryWarningTracker()
        var reading = AirPodsBatteryReading(address: "AA:BB", name: "AirPods", symbol: "airpods", left: 19, right: 100, main: nil, observedAt: now)
        XCTAssertEqual(tracker.nextWarning(reading, warnings: warnings, now: now)?.percentage, 20)
        tracker.markDelivered(reading, warnings: warnings, now: now)
        XCTAssertNil(tracker.nextWarning(reading, warnings: warnings, now: now))
        reading.left = 4
        XCTAssertEqual(tracker.nextWarning(reading, warnings: warnings, now: now)?.percentage, 5)
        tracker.markDelivered(reading, warnings: warnings, now: now)
        XCTAssertNil(tracker.nextWarning(reading, warnings: warnings, now: now))
        XCTAssertEqual(tracker.delivered.count, 3)
        reading.left = 13
        for warning in warnings { tracker.recover(reading, threshold: warning.percentage, now: now) }
        XCTAssertEqual(tracker.delivered, [AirPodsBatteryWarningTracker.key(address: reading.address, threshold: 20)])
        reading.left = 10
        XCTAssertEqual(tracker.nextWarning(reading, warnings: warnings, now: now)?.percentage, 10)
        reading.leftCharging = true
        XCTAssertNil(tracker.nextWarning(reading, warnings: warnings, now: now))
    }
    func testAirPodsConnectionKeepsSeparateLevelsAndDisconnectionSnapshot() {
        let reading = AirPodsBatteryReading(address: "AA", name: "AirPods", symbol: "airpods", left: 50, right: 100, main: nil, observedAt: Date())
        let event = AccessoryConnectionEvent(address: "AA", name: "AirPods", symbol: "airpods", kind: .airPods, connected: true).updating(reading)
        XCTAssertEqual(event.left, 50); XCTAssertEqual(event.right, 100)
        XCTAssertEqual(event.detail, "Left 50%  ·  Right 100%")
        let disconnected = AccessoryConnectionEvent(address: event.address, name: event.name, symbol: event.symbol, kind: .airPods,
            connected: false, left: event.left, right: event.right)
        XCTAssertEqual(disconnected.status, "Disconnected")
        XCTAssertEqual(disconnected.detail, "Last reported: Left 50%  ·  Right 100%")
        let wrong = AirPodsBatteryReading(address: "BB", name: "AirPods", symbol: "airpods", left: 1, right: 1, main: nil, observedAt: Date())
        XCTAssertEqual(event.updating(wrong), event)
    }
    func testAirPodsArtworkMatchesModelAndRetainsExplicitProThirdIdentity() {
        XCTAssertEqual(AirPodsArtworkModel.resolve(symbol: "airpods.gen4", name: "My earbuds"), .fourth)
        XCTAssertEqual(AirPodsArtworkModel.resolve(symbol: "airpods.gen3", name: "My earbuds"), .third)
        XCTAssertEqual(AirPodsArtworkModel.resolve(symbol: "airpods.pro", name: "AirPods Pro 3"), .proThird)
        XCTAssertEqual(AirPodsArtworkModel.resolve(symbol: "airpods.pro", name: "AirPods Pro"), .pro)
        XCTAssertEqual(AirPodsArtworkModel.resolve(symbol: "airpodsmax", name: "My headphones"), .max)
        let event = AccessoryConnectionEvent(address: "A", name: "My earbuds", symbol: "airpods.pro", kind: .airPods,
            connected: true, artworkModel: .proThird)
        let reading = AirPodsBatteryReading(address: "A", name: "My earbuds", symbol: "airpods.pro", left: 50,
            right: 90, main: nil, observedAt: Date())
        XCTAssertEqual(event.updating(reading).artworkModel, .proThird)
    }
    func testAirPodsArtworkAtlasesContainAllFramesAtExpectedResolution() throws {
        for model in AirPodsArtworkModel.allCases where model != .max {
            let image = try XCTUnwrap(NSImage(named: model.assetName), model.rawValue)
            let atlas = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
            XCTAssertEqual(atlas.width, 192 * 8)
            XCTAssertEqual(atlas.height, 258 * 8)
        }
    }
    func testAirPodsArtworkSlowPlaybackEndpointsAndReverseAreBounded() {
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: -1, connected: true), 0)
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: 0, connected: false), 63)
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: AirPodsArtworkModel.duration / 2, connected: true), 31)
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: AirPodsArtworkModel.duration / 2, connected: false), 32)
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: 99, connected: true), 63)
        XCTAssertEqual(AirPodsArtworkModel.frame(elapsed: 99, connected: false), 0)
    }
    func testMouseCountdownWaitsForBatteryThenStartsOnceForFullConfiguredDuration() {
        var delayed = MouseBatteryPresentationClock(duration: 2, hasBattery: false)
        XCTAssertTrue(delayed.waitingForBattery)
        XCTAssertTrue(delayed.initialHideDelay.isInfinite)
        XCTAssertEqual(delayed.resolveBattery(), 2)
        XCTAssertFalse(delayed.waitingForBattery)
        XCTAssertNil(delayed.resolveBattery(), "Subsequent battery changes must not restart the timer")
        var ready = MouseBatteryPresentationClock(duration: 2, hasBattery: true)
        XCTAssertEqual(ready.initialHideDelay, 2)
        XCTAssertNil(ready.resolveBattery())
        XCTAssertEqual(MouseBatteryPresentationClock(duration: 0, hasBattery: true).initialHideDelay, 1)
        XCTAssertEqual(MouseBatteryPresentationClock(duration: 100, hasBattery: true).initialHideDelay, 60)
    }
    func testMouseUnavailableFallbackStartsConfiguredReadTimeWithoutStayingForever() {
        var clock = MouseBatteryPresentationClock(duration: 4, hasBattery: false)
        XCTAssertEqual(MouseBatteryPresentationClock.unavailableTimeout, 15)
        XCTAssertEqual(clock.resolveUnavailable(), 4)
        XCTAssertNil(clock.resolveUnavailable())
        // If a late first reading appears while the unavailable card is still
        // visible, the user must still receive its entire measured read time.
        XCTAssertEqual(clock.resolveBattery(), 4)
        XCTAssertNil(clock.resolveBattery())
        XCTAssertNil(clock.resolveUnavailable())
    }
    func testMouseConnectionEdgesStaySilentAtStartupAndDeduplicateNativeAndPollSignals() {
        var presence = MouseConnectionPresence()
        XCTAssertTrue(presence.arrivals(in: ["existing"]).isEmpty)
        XCTAssertEqual(presence.arrivals(in: ["existing", "mouse"]), ["mouse"])
        XCTAssertTrue(presence.arrivals(in: ["existing", "mouse"]).isEmpty)
        presence.disconnected("mouse")
        // A reconnect entirely between fallback polls is still a new edge.
        XCTAssertEqual(presence.arrivals(in: ["existing", "mouse"]), ["mouse"])
        presence.resetBaseline()
        XCTAssertTrue(presence.arrivals(in: ["existing", "mouse", "connected-while-locked"]).isEmpty)
    }
    func testMouseSystemPowerSnapshotUsesFreshCapacityAndRejectsInvalidSources() {
        func source(_ name: String, _ current: Any, _ maximum: Any = 100) -> [String: Any] {
            ["Type": "Accessory Source", "Name": name, "Current Capacity": current, "Max Capacity": maximum]
        }
        var absent = source("Absent", 50); absent["Is Present"] = false
        var internalBattery = source("Mac", 90); internalBattery["Type"] = "InternalBattery"
        let readings = AccessorySystemPowerSource.decode([
            source("Mouse", 97), source("Empty", 0), source("Scaled", 100, 200),
            source("Invalid", 255), source("Negative", -1), source("ZeroMax", 1, 0),
            source("Boolean", true), absent, internalBattery,
            source("Duplicate", 10), source("Duplicate", 20)
        ])
        XCTAssertEqual(readings["Mouse"], [97])
        XCTAssertEqual(readings["Empty"], [0])
        XCTAssertEqual(readings["Scaled"], [50])
        for name in ["Invalid", "Negative", "ZeroMax", "Boolean", "Absent", "Mac"] { XCTAssertNil(readings[name]) }
        XCTAssertNil(AccessoryPowerReadings.level(name: "Duplicate", connectedNames: ["Duplicate"], readings: readings))
        // An empty early snapshot does not hide a reading published just after it.
        XCTAssertTrue(AccessorySystemPowerSource.decode([]).isEmpty)
        XCTAssertEqual(AccessorySystemPowerSource.decode([source("Mouse", 96)])["Mouse"], [96])
    }
    func testMouseReadingSurvivesMacRomanNameInAnotherAccessory() throws {
        let report = " -Kay Hsen’s AirPods (id=1)\t56%; discharging present: true\n -Inphic BT Mouse (id=2)\t98%; \n"
        let data = try XCTUnwrap(report.data(using: .macOSRoman))
        XCTAssertNil(String(data: data, encoding: .utf8))
        XCTAssertEqual(AccessoryPowerReadings.parse(data)["Inphic BT Mouse"], [98])
        XCTAssertEqual(AccessoryPowerReadings.parse(data)["Kay Hsen’s AirPods"], [56])
    }
    func testMousePowerReadingAcceptsRealReportAndRejectsAmbiguityAndSentinels() {
        let report = "Now drawing from 'AC Power'\n -Inphic BT Mouse (id=42210195)\t98%; \n -Other Mouse (id=3)\t1%; discharging present: true\n -Invalid Mouse (id=4)\t255%; \n"
        let readings = AccessoryPowerReadings.parse(report)
        XCTAssertEqual(AccessoryPowerReadings.level(name: "Inphic BT Mouse", connectedNames: ["Inphic BT Mouse"], readings: readings), 98)
        XCTAssertEqual(readings["Other Mouse"], [1])
        XCTAssertNil(readings["Invalid Mouse"])
        XCTAssertNil(AccessoryPowerReadings.level(name: "Inphic BT Mouse", connectedNames: ["Inphic BT Mouse", "Inphic BT Mouse"], readings: readings))
        XCTAssertNil(AccessoryPowerReadings.level(name: "missing", connectedNames: ["missing"], readings: readings))
        XCTAssertEqual(AccessoryConnectionEvent.mousePreview.detail, "98%")
    }
    func testAccessoryHUDSizesStayCameraSafeInsidePreviewCanvas() {
        let closed = CGSize(width: 179, height: 32)
        XCTAssertEqual(AccessoryConnectionLayout.surface(closed: closed, style: .compact), CGSize(width: 435, height: 32))
        XCTAssertEqual(AccessoryConnectionLayout.surface(closed: closed, style: .standard), CGSize(width: 369, height: 120))
        XCTAssertEqual(AccessoryConnectionLayout.surface(closed: closed, style: .standard, kind: .airPods),
                       CGSize(width: 270, height: 80))
        XCTAssertEqual(AccessoryConnectionLayout.surface(closed: closed, style: .standard, kind: .airPods, island: true),
                       CGSize(width: 250, height: 48))
        for style in [BatteryNotificationStyle.compact, .standard] {
            let surface = AccessoryConnectionLayout.surface(closed: closed, style: style)
            let canvas = BatteryPreviewLayout.canvas(surface: surface, opened: CGSize(width: 640, height: 200))
            XCTAssertGreaterThanOrEqual(canvas.width, surface.width)
            XCTAssertGreaterThanOrEqual(canvas.height, surface.height)
        }
    }

    @MainActor
    func testExpandedAirPodsCardKeepsItsSizeWhenBatteryArrives() throws {
        var event = AccessoryConnectionEvent(address: "test-airpods", name: "Long AirPods Pro Name",
            symbol: "airpods.pro", kind: .airPods, connected: true)
        let left = AirPodsBatteryReading(address: event.address, name: event.name, symbol: event.symbol,
            left: 100, observedAt: Date())
        let right = AirPodsBatteryReading(address: event.address, name: event.name, symbol: event.symbol,
            right: 87, observedAt: Date())
        let pending = event
        let partial = event.updating(left)
        event = partial.updating(right)
        XCTAssertEqual(event.detail, "Left 100%  ·  Right 87%")
        for island in [false, true] {
            let closed = island ? CGSize(width: 96, height: 25) : CGSize(width: 179, height: 32)
            for style in [BatteryNotificationStyle.compact, .standard] {
                let expected = AccessoryConnectionLayout.surface(closed: closed, style: style, kind: .airPods, island: island)
                for snapshot in [pending, partial, event] {
                    let renderer = ImageRenderer(content: AccessoryConnectionActivityView(event: snapshot,
                        style: style, closedNotchWidth: closed.width, baseHeight: closed.height,
                        isDynamicIslandMode: island, topCornerRadius: 7).background(.black))
                    let image = try XCTUnwrap(renderer.nsImage)
                    XCTAssertEqual(image.size, expected)
                }
            }
        }
    }

    @MainActor
    func testLateAirPodsBatteryUpdatesTheExistingActivity() async throws {
        let previousSetting = UserDefaults.standard.object(forKey: "enableSystemHUD")
        Defaults[.enableSystemHUD] = true
        let model = BatteryStatusViewModel.shared
        let coordinator = DynamicIslandViewCoordinator.shared
        let previousExpansion = coordinator.expandingView
        let address = "test-airpods-late"
        defer {
            model.dismissAccessoryConnection(address: address)
            coordinator.expandingView = previousExpansion
            if let previousSetting { UserDefaults.standard.set(previousSetting, forKey: "enableSystemHUD") }
            else { UserDefaults.standard.removeObject(forKey: "enableSystemHUD") }
        }
        let event = AccessoryConnectionEvent(address: address, name: "AirPods", symbol: "airpods.pro",
            kind: .airPods, connected: true)
        model.presentAccessoryConnection(event, style: .standard, duration: 3)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(coordinator.expandingView.show)
        XCTAssertEqual(model.activeAccessoryConnection, event)
        let identity = model.activeTemporaryHUDToken
        let originalDuration = coordinator.expandingView.autoHideDuration
        var updated = event
        updated.left = 100
        model.updateAirPodsConnectionBattery(updated)
        XCTAssertEqual(model.activeAccessoryConnection?.left, 100)
        updated.right = 87
        model.updateAirPodsConnectionBattery(updated)
        XCTAssertEqual(model.activeAccessoryConnection?.right, 87)
        XCTAssertEqual(model.activeTemporaryHUDToken, identity)
        XCTAssertEqual(coordinator.expandingView.autoHideDuration, originalDuration)
        XCTAssertTrue(model.accessoryCanvasActive)
    }

    @MainActor
    func testFinishedTimerWhileRecordingFitsBothSurfacesAndKeepsTopAnchor() throws {
        let screen = CGRect(x: -1024, y: 96, width: 1024, height: 768)
        for (island, closed) in [(false, CGSize(width: 179, height: 32)), (true, CGSize(width: 96, height: 23))] {
            let expected = TimerFinishedPopup.size(closed: closed, island: island)
            let panel = CGSize(width: 620, height: 230)
            let topInset: CGFloat = island ? 1 : 0
            for recording in [true, false] {
                let renderer = ImageRenderer(content: TimerFinishedPopup(closedSize: closed, island: island,
                    recording: recording, timerName: "A long timer name for the layout check", onStop: {}).background(.black))
                let image = try XCTUnwrap(renderer.nsImage)
                XCTAssertEqual(image.size, expected)
            }
            let alert = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: closed,
                renderedSize: expected, topInset: topInset)
            let recording = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: closed,
                renderedSize: CGSize(width: island ? 112 : 275, height: closed.height), topInset: topInset)
            XCTAssertEqual(alert.maxY, recording.maxY)
            XCTAssertEqual(alert.midX, recording.midX)
            XCTAssertEqual(recordingTransitionCanvas(surface: expected, opened: panel), panel)
        }
    }

    @MainActor
    func testTimerFinishesAndClearsWhileRecordingAcrossConnectedDisplays() async throws {
        let screens = NSScreen.screens
        guard screens.contains(where: { $0.safeAreaInsets.top > 0 }),
              screens.contains(where: { $0.safeAreaInsets.top == 0 }) else {
            throw XCTSkip("Connect a notchless display to exercise the real screen dimensions")
        }
        let recording = ScreenRecordingManager.shared
        let startedRecording = recording.isRecording
        let timer = TimerManager.shared
        guard !timer.isTimerActive else { throw XCTSkip("Preserve the existing timer") }
        recording.isRecording = true
        defer {
            if timer.isTimerActive { timer.stopTimer() }
            recording.isRecording = startedRecording
        }
        timer.startTimer(duration: 1, name: "Handoff test")
        let deadline = ContinuousClock().now + .seconds(4)
        while !timer.isFinished && ContinuousClock().now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(timer.isFinished)
        for screen in screens {
            let island = screen.safeAreaInsets.top == 0
            let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
            let closed = island ? CompactIslandMetrics.idleSize(menuBarHeight: barHeight)
                : CGSize(width: PhysicalNotchLayout.measuredWidth(for: screen) ?? 179, height: screen.safeAreaInsets.top)
            let inset = island ? CompactIslandMetrics.topInset(menuBarHeight: barHeight, gap: 0) : 0
            let size = TimerFinishedPopup.size(closed: closed, island: island)
            let finished = ClosedSurfaceHoverGeometry.frame(screenFrame: screen.frame, fallbackSize: closed,
                renderedSize: size, topInset: inset)
            let resting = ClosedSurfaceHoverGeometry.frame(screenFrame: screen.frame, fallbackSize: closed,
                renderedSize: closed, topInset: inset)
            XCTAssertEqual(finished.maxY, resting.maxY)
            XCTAssertEqual(finished.midX, resting.midX)
            XCTAssertTrue(screen.frame.contains(finished))
        }
        timer.stopTimer()
        XCTAssertFalse(timer.isTimerActive)
        XCTAssertFalse(timer.isFinished)
        XCTAssertTrue(recording.isRecording)
    }

    func testRealExpandedBatteryCanvasContainsTheEntireFullAndLowCard() {
        let closed = CGSize(width: 179, height: 32)
        for (kind, card, oldWidth) in [
            (BatteryTemporaryHUDKind.fullBattery, CGSize(width: 319, height: 102), CGFloat(259)),
            (.lowBattery, CGSize(width: 329, height: 107), CGFloat(279))
        ] {
            let canvas = BatteryTemporaryHUDLayout.surface(kind: kind, style: .standard, closed: closed)
            let cardFrame = CGRect(x: (canvas.width - card.width) / 2, y: 0, width: card.width, height: card.height)
            XCTAssertTrue(CGRect(origin: .zero, size: canvas).contains(cardFrame), "Real alerts need rounded ends outside the old window width")
            XCTAssertLessThan(oldWidth, card.width, "Reproduce the pre-fix window clipping independently of preview reservation")
            XCTAssertEqual(canvas, card)
        }
    }

    func testSharedBatterySurfacePreservesCompactAndOtherPowerEventDimensions() {
        for closed in [CGSize(width: 179, height: 32), CGSize(width: 185, height: 30)] {
            for kind in [BatteryTemporaryHUDKind.charging, .unplugged, .lowBattery, .fullBattery, .lowPowerEnabled, .lowPowerDisabled] {
                XCTAssertEqual(BatteryTemporaryHUDLayout.surface(kind: kind, style: .compact, closed: closed),
                    CGSize(width: closed.width + 180, height: closed.height))
            }
            for kind in [BatteryTemporaryHUDKind.charging, .unplugged, .lowPowerEnabled, .lowPowerDisabled] {
                XCTAssertEqual(BatteryTemporaryHUDLayout.surface(kind: kind, style: .standard, closed: closed),
                    CGSize(width: closed.width + 190, height: closed.height + 70))
            }
        }
    }

    func testBatteryPreviewCanvasRetainsExpandedCardsRoundedEdges() {
        let card = CGSize(width: 329, height: 107)
        let oldCanvas = CGSize(width: 279, height: 107)
        XCTAssertLessThan(oldCanvas.width, card.width)
        let previewCanvas = BatteryPreviewLayout.canvas(surface: card, opened: CGSize(width: 640, height: 200))
        XCTAssertEqual(previewCanvas, CGSize(width: 640, height: 200))
        let cardFrame = CGRect(x: (previewCanvas.width - card.width) / 2, y: 0, width: card.width, height: card.height)
        XCTAssertTrue(CGRect(origin: .zero, size: previewCanvas).contains(cardFrame))
        let larger = BatteryPreviewLayout.canvas(surface: CGSize(width: 700, height: 260), opened: CGSize(width: 640, height: 200))
        XCTAssertEqual(larger, CGSize(width: 700, height: 260))
    }

    func testAirPodsLowestEarbudIsNotMaskedByFullCaseOrOtherBud() throws {
        let reading = try XCTUnwrap(AirPodsBatteryReading.decode(["BatteryPercentLeft": 15, "BatteryPercentRight": 80, "BatteryPercentCase": 100],
            address: "AA:BB", name: "AirPods Pro", symbol: "airpods.pro", observedAt: Date()))
        XCTAssertEqual(reading.listeningLevel, 15)
        XCTAssertEqual(reading.detail, "Left 15%  ·  Right 80%")
    }
    func testAirPodsOnePercentAndUnknownSentinelsAreHandledCorrectly() throws {
        XCTAssertEqual(AirPodsBatteryReading.percentage(1), 1)
        XCTAssertEqual(AirPodsBatteryReading.percentage("1%"), 1)
        XCTAssertEqual(AirPodsBatteryReading.percentage("100%"), 100)
        XCTAssertEqual(AirPodsBatteryReading.percentage(0), 0)
        for value: Any in [255, -1, true, Double.nan, "Unknown", 0.8] { XCTAssertNil(AirPodsBatteryReading.percentage(value)) }
        XCTAssertNil(AirPodsBatteryReading.decode(["BatteryPercentCase": 5], address: "A", name: "AirPods", symbol: "airpods", observedAt: Date()))
    }
    func testAirPodsChargingEarbudIsExcludedButDischargingBudStillWarns() throws {
        let reading = try XCTUnwrap(AirPodsBatteryReading.decode(["BatteryPercentLeft": 1, "BatteryPercentRight": 15, "BatteryIsChargingLeft": true],
            address: "A", name: "AirPods", symbol: "airpods", observedAt: Date()))
        XCTAssertEqual(reading.listeningLevel, 15)
    }
    func testAirPodsMaxSingleBatteryAndChargingState() throws {
        let reading = try XCTUnwrap(AirPodsBatteryReading.decode(["BatteryPercentSingle": 8, "BatteryIsCharging": true],
            address: "A", name: "AirPods Max", symbol: "airpodsmax", observedAt: Date()))
        XCTAssertNil(reading.listeningLevel)
        XCTAssertEqual(reading.recoveryLevel, 8)
    }
    func testAirPodsProfilerFieldsKeepSeparateEarbuds() throws {
        let reading = try XCTUnwrap(AirPodsBatteryReading.decode(["device_batteryLevelLeft": "12%", "device_batteryLevelRight": "26%", "device_batteryLevelCase": "80%"],
            address: "A", name: "AirPods", symbol: "airpods", observedAt: Date()))
        XCTAssertEqual(reading.listeningLevel, 12)
    }
    func testAirPodsWarningOncePerChargeCycleAcrossReconnectAndRestart() {
        let now = Date()
        var reading = AirPodsBatteryReading(address: "AA:BB", name: "AirPods", symbol: "airpods", left: 20, right: 24, main: nil, observedAt: now)
        var tracker = AirPodsBatteryWarningTracker()
        XCTAssertTrue(tracker.shouldWarn(reading, threshold: 20, now: now))
        tracker.markDelivered(reading, threshold: 20)
        tracker = AirPodsBatteryWarningTracker(delivered: tracker.delivered)
        XCTAssertFalse(tracker.shouldWarn(reading, threshold: 20, now: now))
        reading.left = 22; tracker.recover(reading, threshold: 20, now: now)
        XCTAssertFalse(tracker.delivered.isEmpty)
        reading.left = 23; tracker.recover(reading, threshold: 20, now: now)
        XCTAssertTrue(tracker.delivered.isEmpty)
        reading.left = 19; XCTAssertTrue(tracker.shouldWarn(reading, threshold: 20, now: now))
    }
    func testAirPodsDevicesAndThresholdChangesAreIndependent() {
        let now = Date()
        let a = AirPodsBatteryReading(address: "AA:BB", name: "A", symbol: "airpods", left: 15, right: 16, main: nil, observedAt: now)
        let b = AirPodsBatteryReading(address: "CC:DD", name: "B", symbol: "airpods", left: 10, right: nil, main: nil, observedAt: now)
        var tracker = AirPodsBatteryWarningTracker(); tracker.markDelivered(a, threshold: 20)
        XCTAssertTrue(tracker.shouldWarn(b, threshold: 20, now: now))
        XCTAssertFalse(tracker.shouldWarn(a, threshold: 10, now: now))
        XCTAssertEqual(AirPodsBatteryWarningTracker.key(address: "AA-BB", threshold: 20), AirPodsBatteryWarningTracker.key(address: "aa:bb", threshold: 20))
    }
    func testAirPodsStaleAndFutureReadingsNeverGenerateWarnings() {
        let now = Date()
        let reading = AirPodsBatteryReading(address: "A", name: "AirPods", symbol: "airpods", left: 5, right: nil, main: nil, observedAt: now)
        let tracker = AirPodsBatteryWarningTracker()
        XCTAssertFalse(tracker.shouldWarn(reading, threshold: 20, now: now.addingTimeInterval(66)))
        XCTAssertFalse(tracker.shouldWarn(reading, threshold: 20, now: now.addingTimeInterval(-1)))
    }
    func testAirPodsLayoutsReserveCameraAndExpandedCardWithinPreviewCanvas() {
        let closed = CGSize(width: 179, height: 32)
        XCTAssertEqual(AirPodsBatteryWarningLayout.surface(closed: closed, style: .compact), CGSize(width: 359, height: 32))
        let expanded = AirPodsBatteryWarningLayout.surface(closed: closed, style: .standard)
        XCTAssertEqual(expanded, CGSize(width: 329, height: 107))
        let canvas = BatteryPreviewLayout.canvas(surface: expanded, opened: CGSize(width: 640, height: 200))
        XCTAssertTrue(CGRect(origin: .zero, size: canvas).contains(CGRect(origin: .zero, size: expanded)))
    }
    func testAirPodsNativePopupRecognizesUserNameAliasForSameAddress() {
        let now = Date()
        let reading = AirPodsBatteryReading(address: "AA:BB", name: "AirPods 4 (ANC)", symbol: "airpods.gen4", left: 10, right: 35, main: nil, observedAt: now)
        let texts = ["Kay Hsen’s AirPods", "Low Battery", "10%"]
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: texts, width: 300, height: 80,
            readings: [reading], labels: ["Low Battery"], now: now))
        XCTAssertNotNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: texts, width: 300, height: 80,
            readings: [reading], labels: ["Low Battery"], aliases: [reading.address: ["Kay Hsen’s AirPods"]], now: now))
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: texts, width: 300, height: 80,
            readings: [reading], labels: ["Low Battery"], aliases: ["other-address": ["Kay Hsen’s AirPods"]], now: now))
        let other = AirPodsBatteryReading(address: "CC:DD", name: "Other AirPods", symbol: "airpods", left: 10, right: 35, main: nil, observedAt: now)
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: texts, width: 300, height: 80,
            readings: [reading, other], labels: ["Low Battery"], aliases: [reading.address: ["Kay Hsen’s AirPods"], other.address: ["Kay Hsen’s AirPods"]], now: now))
    }
    func testNativeDuplicateCanBeDismissedWhileAnotherNotchViewIsOpen() {
        let now = Date()
        XCTAssertEqual(AirPodsNativeWarningReplayPolicy.action(delivered: true, hasMeasuredReading: true,
            lastPresentation: nil, canPresent: false, now: now), .dismissDuplicate)
        XCTAssertEqual(AirPodsNativeWarningReplayPolicy.action(delivered: false, hasMeasuredReading: true,
            lastPresentation: nil, canPresent: false, now: now), .queueAndDismiss)
        XCTAssertEqual(AirPodsNativeWarningReplayPolicy.action(delivered: false, hasMeasuredReading: true,
            lastPresentation: nil, canPresent: true, now: now), .presentAndDismiss)
        XCTAssertEqual(AirPodsNativeWarningReplayPolicy.action(delivered: false, hasMeasuredReading: false,
            lastPresentation: now, canPresent: false, now: now), .dismissDuplicate)
    }
    func testAirPodsNativePopupMatcherRejectsConnectionsCaseWarningsAndUnrelatedApps() {
        let now = Date(); let reading = AirPodsBatteryReading(address: "A", name: "Kay’s AirPods Pro", symbol: "airpods.pro", left: 10, right: 12, main: nil, observedAt: now)
        func match(_ owner: String, _ texts: [String], height: CGFloat = 80) -> AirPodsBatteryReading? {
            AirPodsNativeLowBatteryMatcher.match(owner: owner, texts: texts, width: 300, height: height, readings: [reading], labels: ["Low Battery"], now: now)
        }
        XCTAssertNotNil(match("com.apple.controlcenter", [reading.name, "Low Battery", "10% "]))
        XCTAssertNil(match("com.apple.controlcenter", [reading.name, "Connected", "10% "]))
        XCTAssertNil(match("com.apple.controlcenter", [reading.name, "Case Low Battery", "10% "]))
        XCTAssertNil(match("com.apple.controlcenter", ["Other AirPods", "Low Battery"]))
        XCTAssertNil(match("com.apple.controlcenter", [reading.name, "Low Battery"], height: 400))
        XCTAssertNil(match("com.apple.notificationcenterui", [reading.name, "Low Battery"]))
        XCTAssertNil(match("com.example.mail", [reading.name, "Low Battery"]))
    }
    func testAirPodsNativePopupMatcherSupportsRenamedDevicesAndLocalizedLowBatteryLabel() {
        let now = Date(); let reading = AirPodsBatteryReading(address: "A", name: "My earbuds", symbol: "airpods", left: 5, right: nil, main: nil, observedAt: now)
        XCTAssertNotNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: [reading.name, "Batterie faible"],
            width: 300, height: 80, readings: [reading], labels: ["Batterie faible"], now: now))
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: [reading.name, "Batterie faible"],
            width: 300, height: 80, readings: [reading], labels: ["Batterie faible"], now: now.addingTimeInterval(70)))
    }

    @MainActor
    func testBatteryHUDKeepsAccessoryAndMacPowerDataOnBothLayouts() throws {
        let left = AirPodsBatteryReading(address: "test", name: "Studio AirPods", symbol: "airpods.pro",
            left: 5, right: 100, main: nil, observedAt: Date())
        var right = left
        right.left = 100
        right.right = 8
        let waitingMouse = AccessoryConnectionEvent(address: "test-mouse", name: "Bluetooth Mouse",
            symbol: "computermouse.fill", kind: .mouse, connected: true)
        var resolvedMouse = waitingMouse
        resolvedMouse.main = 64

        func hud(_ kind: BatteryTemporaryHUDKind, _ style: BatteryNotificationStyle,
                 pods: AirPodsBatteryReading? = nil, accessory: AccessoryConnectionEvent? = nil,
                 override: Int? = nil, lowPowerOverride: Bool? = nil, critical: Bool = false) -> BatteryHUDPresentation {
            BatteryHUDPresentation(kind: kind, style: style, accessory: accessory, airPodsWarning: pods,
                level: 100, levelOverride: override, lowPowerMode: false,
                lowPowerOverride: lowPowerOverride, critical: critical)
        }

        let leftWarning = hud(.lowBattery, .compact, pods: left, override: 5)
        let rightWarning = hud(.lowBattery, .standard, pods: right, override: 8)
        let waitingConnection = hud(.lowBattery, .compact, accessory: waitingMouse)
        let resolvedConnection = hud(.lowBattery, .compact, accessory: resolvedMouse)
        let airPodsConnection = hud(.lowBattery, .standard, accessory: .airPodsPreview)
        let macLow = hud(.lowBattery, .standard, override: 7, lowPowerOverride: true, critical: true)
        let unplugged = hud(.unplugged, .compact, override: 71)
        let macFull = hud(.fullBattery, .compact)
        let charging = hud(.charging, .standard, override: 95)
        XCTAssertEqual(leftWarning.content, .airPodsWarning(left))
        XCTAssertEqual(rightWarning.content, .airPodsWarning(right))
        XCTAssertEqual(waitingConnection.content, .accessory(waitingMouse))
        XCTAssertEqual(resolvedConnection.content, .accessory(resolvedMouse))
        XCTAssertEqual(macLow.content, .macPower(kind: .lowBattery, level: 7, lowPowerMode: true, critical: true))
        XCTAssertEqual(unplugged.content, .macPower(kind: .unplugged, level: 71, lowPowerMode: false, critical: false))
        XCTAssertEqual(macFull.content, .macPower(kind: .fullBattery, level: 100, lowPowerMode: false, critical: false))

        let cards = [leftWarning, rightWarning, waitingConnection, resolvedConnection,
            airPodsConnection, macLow, unplugged, macFull, charging]
        for island in [false, true] {
            let closed = island ? CGSize(width: 96, height: 23) : CGSize(width: 179, height: 32)
            XCTAssertEqual(waitingConnection.surface(closed: closed, island: island),
                resolvedConnection.surface(closed: closed, island: island), "Late battery must not resize the card")
            let renderer = ImageRenderer(content: VStack(spacing: 10) {
                ForEach(cards.indices, id: \.self) { index in
                    let card = cards[index]
                    BatteryHUDCard(presentation: card, closed: closed, island: island, topCornerRadius: island ? 0 : 7)
                        .background(.black, in: island ? AnyShape(RoundedRectangle(cornerRadius: min(24, card.surface(closed: closed, island: true).height / 2)))
                            : AnyShape(NotchShape(topCornerRadius: 7, bottomCornerRadius: card.style == .compact ? 16 : 32)))
                }
            }.padding(12).background(Color.gray).environment(\.colorScheme, .dark))
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.nsImage)
            let expectedWidth = cards.map { $0.surface(closed: closed, island: island).width }.max()! + 24
            let height = cards.reduce(CGFloat(0)) { $0 + $1.surface(closed: closed, island: island).height }
            XCTAssertEqual(image.size.width, expectedWidth, accuracy: 1)
            XCTAssertEqual(image.size.height, height + CGFloat(cards.count - 1) * 10 + 24, accuracy: 1)
            let attachment = XCTAttachment(image: image)
            attachment.name = island ? "Battery alerts - floating island" : "Battery alerts - physical notch"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testAirPodsNativeRingIsLiveSourceWhenCacheIsHigherOrUnknown() throws {
        let now = Date()
        let old = AirPodsBatteryReading(address: "A", name: "AirPods", symbol: "airpods", left: 25, right: 30, main: nil, observedAt: now)
        let live = try XCTUnwrap(AirPodsNativeLowBatteryMatcher.readingFromPopup(old, texts: ["AirPods", "Low Battery", "10"], now: now))
        XCTAssertEqual(live.listeningLevel, 10)
        XCTAssertNil(live.left) // Do not invent which bud the native ring represents.
        let unknown = AirPodsBatteryReading(address: "A", name: "AirPods", symbol: "airpods", left: nil, right: nil, main: nil, observedAt: now)
        XCTAssertEqual(AirPodsNativeLowBatteryMatcher.readingFromPopup(unknown, texts: ["1%"], now: now)?.listeningLevel, 1)
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.readingFromPopup(unknown, texts: ["AirPods Pro 3", "Unknown"], now: now))
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.readingFromPopup(unknown, texts: ["83%"], now: now))
    }
    func testAirPodsNativePopupSameNamesAreAmbiguous() {
        let now = Date()
        let first = AirPodsBatteryReading(address: "A", name: "AirPods", symbol: "airpods", left: 10, right: nil, main: nil, observedAt: now)
        let second = AirPodsBatteryReading(address: "B", name: "AirPods", symbol: "airpods", left: 5, right: nil, main: nil, observedAt: now)
        XCTAssertNil(AirPodsNativeLowBatteryMatcher.match(owner: "com.apple.controlcenter", texts: ["AirPods", "Low Battery"],
            width: 300, height: 80, readings: [first, second], labels: ["Low Battery"], now: now))
    }

    func testAirPodsNativeOnlyWarningsRemainAvailableWithoutMeasuredRecovery() {
        let now = Date()
        XCTAssertFalse(AirPodsNativeWarningReplayPolicy.shouldPresent(delivered: true, hasMeasuredReading: true, lastPresentation: nil, now: now))
        XCTAssertTrue(AirPodsNativeWarningReplayPolicy.shouldPresent(delivered: true, hasMeasuredReading: false, lastPresentation: nil, now: now))
        XCTAssertFalse(AirPodsNativeWarningReplayPolicy.shouldPresent(delivered: false, hasMeasuredReading: false, lastPresentation: now.addingTimeInterval(-60), now: now))
        XCTAssertTrue(AirPodsNativeWarningReplayPolicy.shouldPresent(delivered: false, hasMeasuredReading: false, lastPresentation: now.addingTimeInterval(-301), now: now))
    }

    func testCompactLowBatteryLabelFitsOutsideCameraAtExistingWidth() throws {
        let descriptor = try XCTUnwrap(NSFont.systemFont(ofSize: 12, weight: .semibold).fontDescriptor.withDesign(.rounded))
        let font = try XCTUnwrap(NSFont(descriptor: descriptor, size: 12))
        let titleWidth = ("Low Battery" as NSString).size(withAttributes: [.font: font]).width
        // Rounded font metrics vary slightly by macOS release. The label may
        // scale within its wing, but must never need the camera lane.
        XCTAssertLessThanOrEqual(titleWidth * BatteryCompactWarningLayout.minimumLabelScale, BatteryCompactWarningLayout.contentWidth)
        for cameraWidth: CGFloat in [179, 185, 200] {
            let totalWidth = cameraWidth + BatteryCompactWarningLayout.extraWidth
            let cameraStart = (totalWidth - cameraWidth) / 2
            let labelEnd = BatteryCompactWarningLayout.outerPadding + BatteryCompactWarningLayout.contentWidth
            XCTAssertEqual(cameraStart - labelEnd, BatteryCompactWarningLayout.cameraClearance)
            XCTAssertEqual(2 * (BatteryCompactWarningLayout.wingWidth + BatteryCompactWarningLayout.outerPadding) + cameraWidth, totalWidth)
        }
    }

    func testCriticalGlowFillsEdgesFeathersInwardAndLeavesCenterTransparent() throws {
        let image = try XCTUnwrap(CriticalBatteryBorderLayout.makeGlowImage(scale: 1, cornerRadius: 18))
        let data = try XCTUnwrap(image.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
        func alpha(_ x: Int, _ y: Int) -> Int { Int(bytes[y * image.bytesPerRow + x * 4 + 3]) }
        XCTAssertGreaterThan(alpha(0, 80), 180) // Flush edge; no inset black gap.
        XCTAssertGreaterThan(alpha(20, 80), 120) // Actual broad glow, not a line/shadow.
        XCTAssertGreaterThan(alpha(40, 80), 40)
        XCTAssertLessThan(alpha(60, 80), 15)
        XCTAssertEqual(alpha(80, 80), 0)
        XCTAssertEqual(alpha(0, 0), 0) // Built-in display's rounded outer corner.
        XCTAssertGreaterThan(alpha(7, 7), 80)
        XCTAssertEqual(alpha(20, 80), alpha(80, 20))
    }

    func testCriticalGlowHandlesRetinaAndSquareExternalDisplays() throws {
        let image = try XCTUnwrap(CriticalBatteryBorderLayout.makeGlowImage(scale: 2, cornerRadius: 0))
        XCTAssertEqual(image.width, 320)
        let data = try XCTUnwrap(image.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
        XCTAssertGreaterThan(bytes[3], 180) // External display corner reaches its actual edge.
        XCTAssertEqual(bytes[160 * image.bytesPerRow + 160 * 4 + 3], 0)
    }

    func testPerWarningStyleOverridesOldLowBatteryStyleInSharedPresentation() {
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .lowBattery, lowWarningOverride: .compact,
            lowDefault: .standard, fullDefault: .standard), .compact)
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .lowBattery, lowWarningOverride: .standard,
            lowDefault: .compact, fullDefault: .compact), .standard)
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .lowBattery, lowWarningOverride: nil,
            lowDefault: .standard, fullDefault: .compact), .standard)
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .fullBattery, lowWarningOverride: .standard,
            lowDefault: .standard, fullDefault: .compact), .compact)
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .charging, lowWarningOverride: .standard,
            lowDefault: .standard, fullDefault: .standard), .compact)
    }

    func testMacPowerEventStyleChoicesDoNotOverrideWarningPresentation() {
        for kind in [BatteryTemporaryHUDKind.charging, .unplugged, .lowPowerEnabled, .lowPowerDisabled] {
            for choice in BatteryNotificationStyle.allCases {
                XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: kind, lowWarningOverride: .standard,
                    lowDefault: .standard, fullDefault: .standard, powerStyle: choice), choice)
            }
        }
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .lowBattery, lowWarningOverride: .compact,
            lowDefault: .standard, fullDefault: .standard, powerStyle: .standard), .compact)
        XCTAssertEqual(BatteryTemporaryHUDPresentation.style(for: .fullBattery, lowWarningOverride: nil,
            lowDefault: .standard, fullDefault: .standard, powerStyle: .compact), .standard)
    }

    func testLowBatteryWarningsFireOnceAtEachDescendingThreshold() {
        var tracker = LowBatteryWarningTracker()
        let warnings = LowBatteryWarning.defaults
        for level: Int in [15, 10, 5, 1] {
            XCTAssertEqual(tracker.update(previous: Float(level + 1), current: Float(level), connectedToPower: false, warnings: warnings)?.percentage, level)
            XCTAssertNil(tracker.update(previous: Float(level + 1), current: Float(level), connectedToPower: false, warnings: warnings))
        }
        XCTAssertEqual(tracker.delivered, [15, 10, 5, 1])
    }

    func testLowBatterySleepDropShowsOnlyMostUrgentCrossedLevel() {
        var tracker = LowBatteryWarningTracker()
        let warning = tracker.update(previous: 25, current: 0, connectedToPower: false, warnings: LowBatteryWarning.defaults)
        XCTAssertEqual(warning?.percentage, 1)
        XCTAssertEqual(warning?.presentation, .critical)
        XCTAssertEqual(tracker.delivered, [15, 10, 5, 1])
    }

    func testChargingRecoveryRearmsWithoutBoundarySpam() {
        var tracker = LowBatteryWarningTracker()
        let warnings = LowBatteryWarning.defaults
        XCTAssertEqual(tracker.update(previous: 16, current: 15, connectedToPower: false, warnings: warnings)?.percentage, 15)
        XCTAssertNil(tracker.update(previous: 15, current: 16, connectedToPower: true, warnings: warnings))
        XCTAssertNil(tracker.update(previous: 16, current: 15, connectedToPower: false, warnings: warnings))
        XCTAssertNil(tracker.update(previous: 15, current: 17, connectedToPower: true, warnings: warnings))
        XCTAssertEqual(tracker.update(previous: 17, current: 15, connectedToPower: false, warnings: warnings)?.percentage, 15)
    }

    func testWarningsIgnorePowerInvalidAndNonDescendingSamples() {
        var tracker = LowBatteryWarningTracker()
        let warnings = LowBatteryWarning.defaults
        XCTAssertNil(tracker.update(previous: 16, current: 15, connectedToPower: true, warnings: warnings))
        XCTAssertNil(tracker.update(previous: 15, current: 16, connectedToPower: false, warnings: warnings))
        XCTAssertNil(tracker.update(previous: 15, current: 15, connectedToPower: false, warnings: warnings))
        XCTAssertNil(tracker.update(previous: .nan, current: 1, connectedToPower: false, warnings: warnings))
        XCTAssertNil(tracker.update(previous: 100, current: -1, connectedToPower: false, warnings: warnings))
        XCTAssertTrue(tracker.delivered.isEmpty)
    }

    func testDisabledDuplicateAndMalformedWarningsAreSafe() {
        let warnings = [LowBatteryWarning(percentage: 15, enabled: false),
            LowBatteryWarning(percentage: 10, duration: 100),
            LowBatteryWarning(percentage: 10, duration: 0, presentation: .critical),
            LowBatteryWarning(percentage: -1), LowBatteryWarning(percentage: 101)]
        var tracker = LowBatteryWarningTracker()
        let warning = tracker.update(previous: 20, current: 9, connectedToPower: false, warnings: warnings)
        XCTAssertEqual(warning?.percentage, 10)
        XCTAssertEqual(warning?.presentation, .critical)
        XCTAssertEqual(warning?.duration, 1)
        XCTAssertEqual(tracker.delivered, [10])
        XCTAssertNil(tracker.update(previous: 20, current: 0, connectedToPower: false, warnings: []))
    }

    func testDeliveredWarningsSurviveRestartAndRecoveredBatteryResetsThem() {
        var tracker = LowBatteryWarningTracker(delivered: [15, 10])
        XCTAssertNil(tracker.update(previous: 11, current: 10, connectedToPower: false, warnings: LowBatteryWarning.defaults))
        tracker.resetRecoveredWarnings(at: 17)
        XCTAssertTrue(tracker.delivered.isEmpty)
        XCTAssertEqual(tracker.update(previous: 17, current: 15, connectedToPower: false, warnings: LowBatteryWarning.defaults)?.percentage, 15)
    }

    func testCustomWarningsAndLegacySettingsAreRetained() {
        let migrated = LowBatteryWarning.initialWarnings(legacyThreshold: 12, legacyDuration: 7, legacyStyle: .standard)
        XCTAssertEqual(migrated.map(\.percentage), [15, 12, 10, 5, 1])
        XCTAssertEqual(migrated.first(where: { $0.percentage == 12 })?.duration, 7)
        XCTAssertEqual(migrated.first(where: { $0.percentage == 12 })?.presentation, .expanded)
        XCTAssertEqual(LowBatteryWarning.initialWarnings(legacyThreshold: 20, legacyDuration: 3, legacyStyle: .standard).map(\.percentage), [15, 10, 5, 1])
        var tracker = LowBatteryWarningTracker()
        let custom = [LowBatteryWarning(percentage: 35, duration: 20, presentation: .expanded, sound: false)]
        XCTAssertEqual(tracker.update(previous: 36, current: 35, connectedToPower: false, warnings: custom), custom[0])
        XCTAssertEqual(LowBatteryWarning.nextPercentage(in: LowBatteryWarning.defaults), 20)
        XCTAssertNil(LowBatteryWarning.nextPercentage(in: (1...99).map { LowBatteryWarning(percentage: $0) }))
    }

    func testBatteryIconStatusColorsAndPriority() {
        XCTAssertEqual(BatteryIconState.resolve(level: 19, charging: false, lowPower: false), .lowCharge)
        XCTAssertEqual(BatteryIconState.resolve(level: 19, charging: true, lowPower: true), .lowCharge)
        XCTAssertEqual(BatteryIconState.resolve(level: 20, charging: false, lowPower: false), .battery)
        XCTAssertEqual(BatteryIconState.resolve(level: 20, charging: true, lowPower: true), .lowPower)
        XCTAssertEqual(BatteryIconState.resolve(level: 80, charging: true, lowPower: false), .charging)
        XCTAssertEqual(BatteryIconState.resolve(level: 80, charging: false, lowPower: false), .battery)
        XCTAssertEqual(BatteryIconState.resolve(level: .nan, charging: false, lowPower: false), .battery)
    }

    func testDesktopToastKeepsCompactCameraSafeWings() {
        let size = DesktopSwitchLayout.contentSize(closedSize: CGSize(width: 179, height: 32))
        XCTAssertEqual(size, CGSize(width: 227, height: 32))
        XCTAssertEqual(DesktopSwitchLayout.wingWidth(height: 32), 24)
        let taller = DesktopSwitchLayout.contentSize(closedSize: CGSize(width: 200, height: 44))
        XCTAssertEqual(taller, CGSize(width: 264, height: 44))
    }

    func testDesktopNumbersUseEachDisplaysCurrentSpaceAndOrder() {
        let snapshot = DesktopSpaceSnapshot.decode([
            ["Display Identifier": "A", "Current Space": ["id64": 42],
             "Spaces": [["id64": 8, "type": 0], ["id64": 42, "type": 0]]],
            ["Display Identifier": "B", "Current Space": ["ManagedSpaceID": 9],
             "Spaces": [["ManagedSpaceID": 9, "type": 0], ["id64": 7, "type": 0]]]
        ])
        XCTAssertEqual(snapshot.numbers, ["A": 2, "B": 1])
    }

    func testFullscreenSpacesAreNotNumberedAsDesktops() {
        let snapshot = DesktopSpaceSnapshot.decode([
            ["Display Identifier": "A", "Current Space": ["id64": 3],
             "Spaces": [["id64": 1, "type": 0], ["id64": 2, "type": 4], ["id64": 3, "type": 0]]],
            ["Display Identifier": "B", "Current Space": ["id64": 2],
             "Spaces": [["id64": 1, "type": 0], ["id64": 2, "type": 4]]]
        ])
        XCTAssertEqual(snapshot.numbers, ["A": 2, "B": 0])
        XCTAssertEqual(snapshot.changes(from: .init(numbers: ["A": 1, "B": 1])), ["A": 2])
        XCTAssertEqual(DesktopSpaceSnapshot(numbers: ["B": 1]).changes(from: .init(numbers: ["B": 0])), ["B": 1])
    }

    func testDesktopChangesIgnoreLaunchAndNewDisplays() {
        let snapshot = DesktopSpaceSnapshot(numbers: ["A": 2, "B": 1])
        XCTAssertTrue(snapshot.changes(from: .init(numbers: [:])).isEmpty)
        XCTAssertTrue(snapshot.changes(from: snapshot).isEmpty)
        XCTAssertEqual(snapshot.changes(from: .init(numbers: ["A": 1])), ["A": 2])
    }

    func testMalformedDesktopSnapshotsDoNotInventNumbers() {
        XCTAssertTrue(DesktopSpaceSnapshot.decode([
            ["Display Identifier": "A", "Spaces": [["id64": 1, "type": 0]]],
            ["Current Space": ["id64": 1], "Spaces": []],
            ["Display Identifier": "B", "Current Space": ["id64": 1], "Spaces": "invalid"]
        ]).numbers.isEmpty)
    }

    @MainActor
    func testDesktopToastDoesNotDisplaceHigherPriorityHUDs() {
        for type: SneakContentType in [.volume, .brightness, .capsLock, .bluetoothAudio, .privacy, .timer, .reminder] {
            XCTAssertFalse(DesktopSwitchManager.canPresent(over: sneakPeek(show: true, type: type)))
        }
        XCTAssertTrue(DesktopSwitchManager.canPresent(over: sneakPeek(show: true, type: .music)))
        XCTAssertTrue(DesktopSwitchManager.canPresent(over: sneakPeek(show: true, type: .desktop)))
        XCTAssertTrue(DesktopSwitchManager.canPresent(over: sneakPeek(show: false, type: .volume)))
    }

    @MainActor
    func testNormalNotchClipInterpolatesTheShapeItActuallyDraws() {
        let closed = NotchShape(topCornerRadius: 7, bottomCornerRadius: 16)
        let opened = NotchShape(topCornerRadius: 21, bottomCornerRadius: 27)
        let start = BreakReminderClipModifier(isActive: false, notchShape: closed, fallback: AnyShape(closed)).resolvedShape
        var end = BreakReminderClipModifier(isActive: false, notchShape: opened, fallback: AnyShape(opened)).resolvedShape
        var delta = end.animatableData - start.animatableData
        delta.scale(by: 0.25)
        end.animatableData = start.animatableData + delta
        let rect = CGRect(x: 0, y: 0, width: 300, height: 100)
        XCTAssertEqual(end.path(in: rect), NotchShape(topCornerRadius: 10.5, bottomCornerRadius: 18.75).path(in: rect))
        XCTAssertNotEqual(end.path(in: rect), opened.path(in: rect))
    }

    @MainActor
    func testBreakClipUsesItsOwnInterpolatedCorners() {
        let closed = NotchShape(topCornerRadius: 7, bottomCornerRadius: 16)
        let preview = NotchShape(topCornerRadius: 7, bottomCornerRadius: 32)
        let start = BreakReminderClipModifier(isActive: true, notchShape: closed, fallback: AnyShape(Circle())).resolvedShape
        var end = BreakReminderClipModifier(isActive: true, notchShape: preview, fallback: AnyShape(Circle())).resolvedShape
        var delta = end.animatableData - start.animatableData
        delta.scale(by: 0.5)
        end.animatableData = start.animatableData + delta
        let rect = CGRect(x: 0, y: 0, width: 380, height: 152)
        XCTAssertEqual(end.path(in: rect), NotchShape(topCornerRadius: 7, bottomCornerRadius: 24).path(in: rect))
    }

    @MainActor
    func testFallbackPillKeepsItsOwnAnimationData() {
        let start = BreakReminderClipModifier(isActive: false, notchShape: NotchShape(),
            fallback: AnyShape(DynamicIslandPillShape(cornerRadius: 16))).resolvedShape
        var end = BreakReminderClipModifier(isActive: false, notchShape: NotchShape(),
            fallback: AnyShape(DynamicIslandPillShape(cornerRadius: 32))).resolvedShape
        var delta = end.animatableData - start.animatableData
        delta.scale(by: 0.5)
        end.animatableData = start.animatableData + delta
        let rect = CGRect(x: 0, y: 0, width: 300, height: 100)
        XCTAssertEqual(end.path(in: rect), DynamicIslandPillShape(cornerRadius: 24).path(in: rect))
    }

    func testMusicWingHoverIsNotCancelledByPhysicalNotchPolling() {
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let fallback = CGSize(width: 179 + 24, height: 32)
        let wingPoint = CGPoint(x: screen.midX - 120, y: screen.maxY - 16)
        let oldFrame = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: fallback, renderedSize: .zero)
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(wingPoint, in: oldFrame))
        let frame = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: fallback,
                                                    renderedSize: CGSize(width: 271, height: 32))
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(wingPoint, in: frame))
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX + 120, y: wingPoint.y), in: frame))
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX + 160, y: wingPoint.y), in: frame))
    }

    func testTallPreviewHoverUsesItsVisibleBody() {
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let frame = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: CGSize(width: 203, height: 32),
                                                    renderedSize: CGSize(width: 380, height: 152))
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX, y: screen.maxY - 120), in: frame))
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX, y: screen.maxY - 170), in: frame))
    }

    func testIdleHoverKeepsExistingFallbackClearanceAndInclusiveTopEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let frame = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: CGSize(width: 203, height: 32),
                                                    renderedSize: CGSize(width: 179, height: 32))
        XCTAssertEqual(frame.size, CGSize(width: 179, height: 32))
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX, y: screen.maxY), in: frame))
        XCTAssertFalse(ClosedSurfaceHoverGeometry.contains(CGPoint(x: screen.midX - 120, y: screen.maxY - 16), in: frame))
    }

    func testShiftedExternalPillHoverFollowsVisiblePosition() {
        let screen = CGRect(x: 1470, y: -100, width: 1920, height: 1080)
        let frame = ClosedSurfaceHoverGeometry.frame(screenFrame: screen, fallbackSize: CGSize(width: 203, height: 32),
            renderedSize: CGSize(width: 271, height: 32), horizontalOffset: 90, topInset: 12)
        XCTAssertEqual(frame.midX, screen.midX + 90)
        XCTAssertEqual(frame.maxY, screen.maxY - 12)
        XCTAssertTrue(ClosedSurfaceHoverGeometry.contains(CGPoint(x: frame.midX - 120, y: frame.maxY - 16), in: frame))
    }

    func testBreakDeadlineCompletesAfterDelayedTickOrSleep() {
        let start = Date(timeIntervalSince1970: 1000)
        let deadline = start.addingTimeInterval(20)
        XCTAssertEqual(BreakReminderManager.remaining(until: deadline, now: start), 20)
        XCTAssertEqual(BreakReminderManager.remaining(until: deadline, now: deadline), 0)
        XCTAssertEqual(BreakReminderManager.remaining(until: deadline, now: start.addingTimeInterval(3600)), 0)
        XCTAssertEqual(BreakReminderManager.remaining(until: deadline, now: deadline.addingTimeInterval(-0.2)), 1)
    }
    func testBreakProgressUsesDeadlineAndClampsAfterSleep() {
        let start = Date(timeIntervalSince1970: 1000)
        let deadline = start.addingTimeInterval(20)
        XCTAssertEqual(BreakReminderManager.progress(until: deadline, duration: 20, now: start), 0)
        XCTAssertEqual(BreakReminderManager.progress(until: deadline, duration: 20, now: start.addingTimeInterval(10)), 0.5)
        XCTAssertEqual(BreakReminderManager.progress(until: deadline, duration: 20, now: start.addingTimeInterval(3600)), 1)
        XCTAssertEqual(BreakReminderManager.progress(until: deadline, duration: 20, now: start.addingTimeInterval(-10)), 0)
        XCTAssertEqual(BreakReminderManager.progress(until: deadline, duration: 0, now: start), 0)
    }
    func testRecordingCannotBlockBreakButTemporaryControlsCan() {
        XCTAssertFalse(BreakReminderManager.yieldsToHUD(show: true, type: .recording))
        XCTAssertTrue(BreakReminderManager.yieldsToHUD(show: true, type: .volume))
        XCTAssertTrue(BreakReminderManager.yieldsToHUD(show: true, type: .brightness))
        XCTAssertFalse(BreakReminderManager.yieldsToHUD(show: false, type: .brightness))
    }

    func testSnappingUsesVisibleFrameAndMultiScreenCoordinates() {
        let visible = CGRect(x: -1920, y: 40, width: 1920, height: 1040)
        let left = WindowSnapManager.target(.left, visibleFrame: visible, ratio: 0.6)
        let right = WindowSnapManager.target(.right, visibleFrame: visible, ratio: 0.6)
        XCTAssertEqual(left.width, 1152, accuracy: 0.001)
        XCTAssertEqual(left.maxX, right.minX, accuracy: 0.001)
        XCTAssertEqual(right.maxX, visible.maxX, accuracy: 0.001)
        XCTAssertEqual(WindowSnapManager.accessibilityRect(left, primaryTop: 1117).minY, 37)
        XCTAssertEqual(WindowSnapManager.target(.maximize, visibleFrame: visible, ratio: 0.6), visible)
    }
    func testDragSnapSelectionOnlyAcceptsVisibleLayoutTiles() {
        let frame = CGRect(x: 100, y: 200, width: 360, height: 90)
        XCTAssertEqual(WindowSnapManager.selection(at: CGPoint(x: 130, y: 260), panelFrame: frame), .left)
        XCTAssertEqual(WindowSnapManager.selection(at: CGPoint(x: 220, y: 260), panelFrame: frame), .right)
        XCTAssertEqual(WindowSnapManager.selection(at: CGPoint(x: 300, y: 260), panelFrame: frame), .maximize)
        XCTAssertEqual(WindowSnapManager.selection(at: CGPoint(x: 400, y: 260), panelFrame: frame), .restore)
        XCTAssertNil(WindowSnapManager.selection(at: CGPoint(x: 193, y: 260), panelFrame: frame))
        XCTAssertNil(WindowSnapManager.selection(at: CGPoint(x: 130, y: 210), panelFrame: frame))
        XCTAssertNil(WindowSnapManager.selection(at: CGPoint(x: 480, y: 260), panelFrame: frame))
    }

    func testBatteryTemperatureDecodesPackCentiDegreesAndRejectsInvalidReadings() throws {
        let temperature = try XCTUnwrap(MacBatteryManager.decodeBatteryTemperature(NSNumber(value: 2709)))
        XCTAssertEqual(temperature, 27.09, accuracy: 0.001)
        XCTAssertNil(MacBatteryManager.decodeBatteryTemperature(nil))
        XCTAssertNil(MacBatteryManager.decodeBatteryTemperature(NSNumber(value: true)))
        XCTAssertNil(MacBatteryManager.decodeBatteryTemperature(NSNumber(value: 65_535)))
    }

    func testBatteryHistoryRetentionPrunesOldAndDuplicateSamples() {
        let now = Date(timeIntervalSince1970: 10_000_000)
        func sample(_ date: Date) -> BatteryHistorySample {
            BatteryHistorySample(date: date, level: 50, charging: false, pluggedIn: false, watts: nil, volts: nil, amps: nil, cycles: nil, health: nil)
        }
        let records = [sample(now), sample(now), sample(now.addingTimeInterval(-31 * 86400)), sample(now.addingTimeInterval(60)), sample(now.addingTimeInterval(-60))]
        let retained = BatteryHistoryManager.retained(records, now: now)
        XCTAssertEqual(retained.count, 2)
        XCTAssertEqual(retained.first?.date, now.addingTimeInterval(-60))
        XCTAssertEqual(retained.last?.date, now)
    }
    func testBatteryTimelineKeepsSixHourAxisDespiteSparseHistory() {
        let now = Date(timeIntervalSince1970: 10_000_000)
        let domain = BatteryHistoryManager.timeDomain(hours: 6, now: now)
        XCTAssertEqual(domain.upperBound.timeIntervalSince(domain.lowerBound), 21_600)
        func sample(_ offset: TimeInterval) -> BatteryHistorySample {
            BatteryHistorySample(date: now.addingTimeInterval(offset), level: 50, charging: false, pluggedIn: false, watts: nil, volts: nil, amps: nil, cycles: nil, health: nil)
        }
        let records = [sample(-21_601), sample(-21_600), sample(-120), sample(-60), sample(0), sample(1)]
        XCTAssertEqual(BatteryHistoryManager.samples(records, in: domain).count, 4)
        XCTAssertEqual(BatteryHistoryManager.samples([sample(-60)], in: domain).count, 1)
        XCTAssertEqual(BatteryHistoryManager.timeDomain(hours: 24, now: now).lowerBound, now.addingTimeInterval(-86_400))
    }
    func testReminderPopUpDoesNotFixOpenHeaderAtClosedWidth() {
        XCTAssertTrue(ClosedSneakPeekSizing.needsFixedSize(
            type: .reminder, style: .standard,
            isVisible: true, isClosed: true, hideOnClosed: false
        ))
        XCTAssertFalse(ClosedSneakPeekSizing.needsFixedSize(
            type: .reminder, style: .standard,
            isVisible: true, isClosed: false, hideOnClosed: false
        ))
        XCTAssertFalse(ClosedSneakPeekSizing.needsFixedSize(
            type: .timer, style: .standard,
            isVisible: true, isClosed: false, hideOnClosed: false
        ))
    }

    func testCompactCapsLockGlyphKeepsCameraClearance() {
        let inset = InlineHUD.capsLockGlyphInset(
            leadingWidth: 56, centerWidth: 190,
            trailingWidth: 0, physicalWidth: 179
        )
        let visibleLeftWing = (56 + 190 + 16 - 190) / 2
        XCTAssertEqual(inset, 12)
        XCTAssertLessThanOrEqual(inset + 20 + 4, CGFloat(visibleLeftWing))

        let widerCameraInset = InlineHUD.capsLockGlyphInset(
            leadingWidth: 56, centerWidth: 190,
            trailingWidth: 0, physicalWidth: 210
        )
        XCTAssertEqual(widerCameraInset, 2)
    }

    func testListeningModePreservesCompactAsymmetricWings() {
        XCTAssertEqual(
            InlineHUD.airPodsListeningModeWidth(closedNotchWidth: 183, gestureProgress: 0),
            183 - 20 + 44 + 180
        )
        XCTAssertEqual(
            InlineHUD.safeWingWidth(leadingWidth: 44, centerWidth: 159, trailingWidth: 180, physicalWidth: 179),
            102
        )
    }

    func testBluetoothNameIsLimitedToTheVisibleLeftWing() {
        let visible = InlineHUD.safeWingWidth(
            leadingWidth: 132, centerWidth: 159, trailingWidth: 112, physicalWidth: 179
        )
        XCTAssertEqual(visible, 112)
        XCTAssertEqual(visible - 25, 87)
    }

    func testRecordingHoverUsesMainOpeningWithoutIntermediateControlExpansion() {
        for sharing in [false, true] {
            for opensOnHover in [false, true] {
                let suppressed = suppressRecordingHoverExpansion(screenSharingAppActive: sharing, opensNotchOnHover: opensOnHover)
                for style in [RecordingHoverStyle.default, .inline] {
                    let layout = RecordingHUDLayout(isVisible: true, stopControlsEnabled: true,
                        hoverStyle: style, expanded: true, suppressHoverExpansion: suppressed)
                    XCTAssertEqual(layout.presentation, sharing || opensOnHover ? .compact : (style == .default ? .expanded : .inline))
                }
            }
        }
    }

    func testRecordingTransitionCanvasContainsClosedAndOpenSurfaces() {
        let opened = CGSize(width: 600, height: 230)
        for closed in [CGSize(width: 311, height: 32), CGSize(width: 355, height: 32),
                       CGSize(width: 319, height: 102), CGSize(width: 650, height: 300)] {
            let canvas = recordingTransitionCanvas(surface: closed, opened: opened)
            XCTAssertGreaterThanOrEqual(canvas.width, closed.width)
            XCTAssertGreaterThanOrEqual(canvas.height, closed.height)
            XCTAssertGreaterThanOrEqual(canvas.width, opened.width)
            XCTAssertGreaterThanOrEqual(canvas.height, opened.height)
            XCTAssertEqual(recordingTransitionCanvas(surface: opened, opened: canvas), canvas)
        }
    }

    func testRecordingWingsKeepCameraClearanceCentered() {
        for presentation in [RecordingHUDPresentation.compact, .inline] {
            let closedWidth: CGFloat = 179
            let surfaceWidth = closedWidth + presentation.extraWidth
            let centerStart = (surfaceWidth - closedWidth) / 2

            XCTAssertEqual(presentation.wingWidth * 2 + closedWidth, surfaceWidth)
            XCTAssertEqual(presentation.wingWidth, centerStart)
            XCTAssertEqual(presentation.wingWidth, presentation == .compact ? 48 : 88)
        }
    }

    func testForegroundHUDTakesSizingPriorityOverRecording() {
        let recording = RecordingHUDLayout(
            isVisible: true,
            stopControlsEnabled: false,
            hoverStyle: .default,
            expanded: false,
            suppressHoverExpansion: false
        )
        let closedSize = CGSize(width: 179, height: 32)

        XCTAssertEqual(
            recording.sizeWhenFrontmost(
                closedNotchSize: closedSize,
                effectiveClosedNotchHeight: 32,
                sneakPeekVisible: false,
                competingExpansionVisible: false
            )?.width,
            275
        )
        XCTAssertNil(recording.sizeWhenFrontmost(
            closedNotchSize: closedSize,
            effectiveClosedNotchHeight: 32,
            sneakPeekVisible: true,
            competingExpansionVisible: false
        ))
        XCTAssertNil(recording.sizeWhenFrontmost(
            closedNotchSize: closedSize,
            effectiveClosedNotchHeight: 32,
            sneakPeekVisible: false,
            competingExpansionVisible: true
        ))
    }

    func testPausedTrackDoesNotDisplaceActiveRecordingIndicator() {
        XCTAssertFalse(hasActiveClosedMusicSnapshot(
            isPlaying: false,
            isPlayerIdle: false,
            hasMusicMetadata: true,
            recordingIndicatorVisible: true
        ))
        XCTAssertTrue(hasActiveClosedMusicSnapshot(
            isPlaying: true,
            isPlayerIdle: false,
            hasMusicMetadata: true,
            recordingIndicatorVisible: true
        ))
    }

    func testPausedTrackKeepsPreviousMusicBehaviorWithoutRecording() {
        XCTAssertTrue(hasActiveClosedMusicSnapshot(
            isPlaying: false,
            isPlayerIdle: false,
            hasMusicMetadata: true,
            recordingIndicatorVisible: false
        ))
    }

    private let screen = CGRect(x: 0, y: 0, width: 1710, height: 1107)
    private let gap: CGFloat = 8

    private func offset(contentWidth: CGFloat, menusEnd: CGFloat, screen: CGRect? = nil) -> CGFloat {
        MenuBarLayout.clearanceOffset(
            contentWidth: contentWidth,
            screenFrame: screen ?? self.screen,
            menusRightEdge: menusEnd,
            gap: gap
        )
    }

    func testShortMenusLeaveTheNotchCentred() {
        // 300pt of content is centred at 855, so it begins at 705. Menus that
        // end at 606 -- Zen's, measured -- are nowhere near it.
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 606), 0)
    }

    func testMenusReachingTheContentPushItRight() {
        // Content begins at 705; menus ending at 720 overlap it by 15, plus the
        // 8pt gap.
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 720), 23)
    }

    func testTheGapAloneIsEnoughToMove() {
        // Menus end exactly where the content begins: no overlap, but they would
        // be flush, so the content still steps aside by the gap.
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 705), 8)
    }

    func testMenusEndingJustShortOfTheGapDoNotMove() {
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 697), 0)
    }

    func testAWiderActivityIsCoveredSooner() {
        // 500pt of content begins at 605, so the same menus that cleared a
        // 300pt activity now overlap it.
        XCTAssertEqual(offset(contentWidth: 500, menusEnd: 606), 9)
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 606), 0)
    }

    func testTheShiftStopsAtTheScreenEdge() {
        // Content this wide has only 105pt of room on the right, so a demand for
        // more than that is capped rather than pushing it off screen.
        let wide: CGFloat = 1500
        let headroom = screen.maxX - (screen.midX - wide / 2 + wide)
        XCTAssertEqual(offset(contentWidth: wide, menusEnd: 1000), headroom)
        XCTAssertEqual(headroom, 105)
    }

    func testContentFillingTheScreenNeverMoves() {
        XCTAssertEqual(offset(contentWidth: 1710, menusEnd: 900), 0)
    }

    func testNoContentMeansNoShift() {
        XCTAssertEqual(offset(contentWidth: 0, menusEnd: 900), 0)
    }

    func testAnExternalDisplayIsMeasuredOnItsOwnGeometry() {
        // A screen that does not start at x=0 -- the arithmetic is in global
        // coordinates, so a second display must not be treated as if it did.
        let external = CGRect(x: 1710, y: 0, width: 2560, height: 1440)
        // Centre is 2990, so 300pt of content begins at 2840.
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 2850, screen: external), 18)
        XCTAssertEqual(offset(contentWidth: 300, menusEnd: 2000, screen: external), 0)
    }

    func testExpandedHeaderUsesExactlyThePhysicalNotchWidth() {
        XCTAssertEqual(
            NotchHeaderLayout.deadSpaceWidth(
                configuredWidth: 160,
                physicalWidth: 185,
                hasPhysicalNotch: true
            ),
            185
        )
    }

    func testConfiguredNotchCanBeWiderThanThePhysicalNotch() {
        XCTAssertEqual(
            NotchHeaderLayout.deadSpaceWidth(
                configuredWidth: 240,
                physicalWidth: 185,
                hasPhysicalNotch: true
            ),
            240
        )
    }

    func testExternalDisplayUsesOnlyTheConfiguredClearance() {
        XCTAssertEqual(
            NotchHeaderLayout.deadSpaceWidth(
                configuredWidth: 160,
                physicalWidth: nil,
                hasPhysicalNotch: false
            ),
            160
        )
    }

    func testPhysicalNotchCannotBeCustomizedNarrowerThanHardware() {
        XCTAssertEqual(
            PhysicalNotchLayout.safeWidth(configuredWidth: 140, measuredWidth: 185),
            185
        )
    }

    func testPhysicalNotchCustomizationCanStillWidenClearance() {
        XCTAssertEqual(
            PhysicalNotchLayout.safeWidth(configuredWidth: 230, measuredWidth: 185),
            230
        )
    }
}

extension MenuBarClearanceTests {
    @MainActor
    func testArtworkReflectionFadesAtEveryEdge() throws {
        for width in [32, 82, 126] {
            let renderer = ImageRenderer(content: ArtworkReflectionMask()
                .frame(width: CGFloat(width + 68), height: CGFloat(width + 16)))
            renderer.scale = 2
            let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            let x = image.pixelsWide / 2, y = image.pixelsHigh / 2
            for (i, j) in [(0, y), (2*x - 1, y), (x, 0), (x, 2*y - 1)] {
                XCTAssertLessThan(try XCTUnwrap(image.colorAt(x: i, y: j)).alphaComponent, 0.04)
            }
            XCTAssertGreaterThan(try XCTUnwrap(image.colorAt(x: x, y: y)).alphaComponent, 0.95)
        }
    }
}

extension MenuBarClearanceTests {
    func testOrbitTrialBoundaryAndPrivateAccess() {
        let start = Date(timeIntervalSince1970: 1800000000)
        let end = start.addingTimeInterval(604800)
        XCTAssertEqual(OrbitEntitlement.resolve(configured: false, unlocked: false, start: nil, now: start), .preview)
        XCTAssertEqual(OrbitEntitlement.resolve(configured: true, unlocked: false, start: nil, now: start), .available)
        XCTAssertEqual(OrbitEntitlement.resolve(configured: true, unlocked: false, start: start, now: end.addingTimeInterval(-1)), .trial(end))
        XCTAssertEqual(OrbitEntitlement.resolve(configured: true, unlocked: false, start: start, now: end), .expired)
        XCTAssertEqual(OrbitEntitlement.resolve(configured: true, unlocked: false, start: end, now: start), .expired)
        XCTAssertEqual(OrbitEntitlement.resolve(configured: false, unlocked: true, start: nil, now: end), .lifetime)
        XCTAssertFalse(OrbitEntitlement.expired.allowed)
        XCTAssertFalse(OrbitEntitlement.available.allowed)
        XCTAssertTrue(OrbitEntitlement.preview.allowed)
        XCTAssertTrue(OrbitEntitlement.lifetime.allowed)
    }

    func testOrbitOfflineLifetimeCode() throws {
        let signer = Curve25519.Signing.PrivateKey()
        let key = signer.publicKey.rawRepresentation
        let message = "orbit1." + String(repeating: "a", count: 64)
        let code = message + "." + (try signer.signature(for: Data(message.utf8))).base64EncodedString()
        XCTAssertTrue(OrbitEntitlement.valid(code, key: key))
        XCTAssertFalse(OrbitEntitlement.valid(code.replacingOccurrences(of: "aaaa", with: "bbbb"), key: key))
        XCTAssertFalse(OrbitEntitlement.valid(code, key: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation))
        XCTAssertFalse(OrbitEntitlement.valid("orbit1..", key: key))
    }

    @MainActor
    func testOrbitAccessScreenSizes() throws {
        for (index,state) in [OrbitEntitlement.available, .expired, .preview, .lifetime, .trial(Date())].enumerated() {
            let screen = OrbitOffer(state: state, restoring: .constant(false), code: .constant(""), error: "",
                                    start: {}, buy: {}, restore: {}, close: {})
            let renderer = ImageRenderer(content: screen.frame(width: 416, height: 590)
                .environment(\.colorScheme, index % 2 == 0 ? .dark : .light))
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(image.width, 416)
            XCTAssertEqual(image.height, 590)
            if ProcessInfo.processInfo.environment["ORBIT_RENDER_ACCESS"] == "1" {
                let bitmap = NSBitmapImageRep(cgImage: image)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "/private/tmp/orbit1763-offer-\(index).png"))
            }
        }
    }
}
