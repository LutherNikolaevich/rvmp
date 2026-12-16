import Foundation
import Observation
import os
import RvmpCore
import XCTest
@testable import RvmpApp

@MainActor
final class AppStateOptimizationTests: XCTestCase {
    func testAppSettingsInitAndReloadPostZeroDidChangeNotifications() {
        let (defaults, suiteName) = makeTestDefaults()
        let center = NotificationCenter()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: center,
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        let notificationCount = OSAllocatedUnfairLock(initialState: 0)
        let observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: nil
        ) { _ in
            notificationCount.withLock { $0 += 1 }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = AppSettings(defaults: defaults)
        state.reloadSettings()
        now = now.addingTimeInterval(1)
        state.tick()

        XCTAssertEqual(notificationCount.withLock { $0 }, 0)
    }

    func testActivityTokenAndSchedulingModesFollowTimerAndPopoverLifecycle() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        XCTAssertEqual(state.scheduleMode, .stopped)
        XCTAssertFalse(state.isActivityActive)

        state.startAll()
        XCTAssertTrue(state.isActivityActive)
        if case .deadline(let delay) = state.scheduleMode {
            XCTAssertEqual(delay, 20 * 60, accuracy: 0.01)
        } else {
            XCTFail("Expected deadline schedule when countdown hidden and popover closed")
        }

        state.setPopoverOpen(true)
        XCTAssertEqual(state.scheduleMode, .periodic(interval: 1, tolerance: 0.25))
        XCTAssertTrue(state.isActivityActive)

        state.setPopoverOpen(false)
        if case .deadline = state.scheduleMode {
        } else {
            XCTFail("Expected return to deadline schedule when popover closes")
        }

        state.pauseAll()
        XCTAssertEqual(state.scheduleMode, .stopped)
        XCTAssertFalse(state.isActivityActive)

        state.resumeAll()
        XCTAssertTrue(state.isActivityActive)
        if case .deadline = state.scheduleMode {
        } else {
            XCTFail("Expected deadline schedule after resume")
        }

        defaults.set(true, forKey: AppSettings.Key.showCountdown)
        state.reloadSettings()
        XCTAssertEqual(state.scheduleMode, .periodic(interval: 1, tolerance: 0.25))
        XCTAssertTrue(state.isActivityActive)
    }

    func testDeadlineModeAdvancesFullIntervalAndFiresDueEvent() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defaults.set(1.0, forKey: AppSettings.Key.eyeMinutes)
        defaults.set(45.0, forKey: AppSettings.Key.waterMinutes)
        defaults.set(25.0, forKey: AppSettings.Key.focusMinutes)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        state.startAll()
        now = now.addingTimeInterval(60)
        state.tick()

        XCTAssertEqual(state.timerState(.eye).remaining, 60, accuracy: 0.01)
        XCTAssertEqual(state.timerState(.water).remaining, 44 * 60, accuracy: 0.01)
        XCTAssertEqual(state.timerState(.pomodoro).remaining, 24 * 60, accuracy: 0.01)
    }

    func testScreenLockAndUnlockNotificationsPauseAndResumeTimers() {
        let (defaults, suiteName) = makeTestDefaults()
        let distributed = NotificationCenter()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: distributed,
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        state.startAll()
        XCTAssertTrue(state.anyRunning)
        XCTAssertTrue(state.isActivityActive)

        distributed.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        XCTAssertFalse(state.anyRunning)
        XCTAssertTrue(state.engine.isSystemPaused)
        XCTAssertEqual(state.scheduleMode, .stopped)
        XCTAssertFalse(state.isActivityActive)

        now = now.addingTimeInterval(300)
        distributed.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        XCTAssertTrue(state.anyRunning)
        XCTAssertFalse(state.engine.isSystemPaused)
        XCTAssertTrue(state.isActivityActive)
        XCTAssertEqual(state.timerState(.eye).remaining, 20 * 60, accuracy: 0.01)
    }

    func testNoOpTicksAndUnchangedMenuBarStateDoNotTriggerObservation() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        let invalidatedWhileIdle = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = state.menuBarSymbol
            _ = state.menuBarCountdownText
        } onChange: {
            invalidatedWhileIdle.withLock { $0 = true }
        }

        now = now.addingTimeInterval(5)
        state.tick()
        XCTAssertFalse(invalidatedWhileIdle.withLock { $0 })

        state.startAll()
        state.setPopoverOpen(true)

        let invalidatedWhileRunningHidden = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = state.menuBarSymbol
            _ = state.menuBarCountdownText
        } onChange: {
            invalidatedWhileRunningHidden.withLock { $0 = true }
        }

        now = now.addingTimeInterval(1)
        state.tick()
        XCTAssertFalse(invalidatedWhileRunningHidden.withLock { $0 })
    }

    func testRedundantReloadAndPopoverCloseDoNotChurnDeadlineTimer() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        state.startAll()
        let generationAfterStart = state.scheduledTimerGeneration

        state.reloadSettings()
        XCTAssertEqual(state.scheduledTimerGeneration, generationAfterStart)

        state.setPopoverOpen(false)
        XCTAssertEqual(state.scheduledTimerGeneration, generationAfterStart)
    }

    func testBreakNowInDeadlineModeAdvancesOtherTimersBeforeResettingEye() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defaults.set(20.0, forKey: AppSettings.Key.eyeMinutes)
        defaults.set(45.0, forKey: AppSettings.Key.waterMinutes)
        defaults.set(25.0, forKey: AppSettings.Key.focusMinutes)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        state.startAll()
        now = now.addingTimeInterval(300)
        state.breakNow()

        XCTAssertEqual(state.timerState(.eye).remaining, 20 * 60, accuracy: 0.01)
        XCTAssertEqual(state.timerState(.water).remaining, 40 * 60, accuracy: 0.01)
        XCTAssertEqual(state.timerState(.pomodoro).remaining, 20 * 60, accuracy: 0.01)
    }

    func testEarlyNoOpTickReSchedulesDeadlineWithoutDroppingFutureDue() {
        let (defaults, suiteName) = makeTestDefaults()
        defaults.set(false, forKey: AppSettings.Key.showCountdown)
        defaults.set(1.0, forKey: AppSettings.Key.eyeMinutes)
        defaults.set(45.0, forKey: AppSettings.Key.waterMinutes)
        defaults.set(25.0, forKey: AppSettings.Key.focusMinutes)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var now = Date(timeIntervalSince1970: 1_000_000)
        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            now: { now }
        )
        defer { state.invalidate() }

        state.startAll()
        state.tick()

        if case .deadline(let delay) = state.scheduleMode {
            XCTAssertEqual(delay, 60, accuracy: 0.01)
        } else {
            XCTFail("Expected deadline schedule to remain active after no-op tick")
        }

        now = now.addingTimeInterval(60)
        state.tick()
        XCTAssertEqual(state.timerState(.eye).remaining, 60, accuracy: 0.01)
        XCTAssertEqual(state.timerState(.water).remaining, 44 * 60, accuracy: 0.01)
    }
}
