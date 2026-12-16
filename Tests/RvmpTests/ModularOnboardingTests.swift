import AutoClickerCore
import Foundation
import RvmpCore
import XCTest
@testable import Rvmp

@MainActor
final class ModularOnboardingTests: XCTestCase {
    private func makeState(
        defaults: UserDefaults,
        distributedCenter: NotificationCenter = NotificationCenter(),
        poster: EventPosting = RecordingPoster(),
        trusted: Bool = true
    ) -> AppState {
        AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: distributedCenter,
            observeWorkspace: false,
            configureNotifications: false,
            configureHotkeys: false,
            autoClickerPoster: poster,
            accessibilityTrustCheck: { trusted }
        )
    }

    private func waitUntil(timeout: TimeInterval = 2, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    func testFreshUserDefaultsStartWithOnboardingPendingAndAutoClickerDisabled() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = makeState(defaults: defaults)
        defer { state.invalidate() }

        XCTAssertTrue(state.needsOnboarding)
        XCTAssertFalse(state.settings.autoClickerEnabled)
        XCTAssertEqual(state.enabledHabits, [.eye, .water, .pomodoro])
        XCTAssertFalse(state.autoClicker.isEnabled)
        XCTAssertFalse(state.autoClicker.isHotkeysInstalled)
    }

    func testCompleteOnboardingSavesSelectionAndUpdatesEnabledModules() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = makeState(defaults: defaults)
        defer { state.invalidate() }

        state.completeOnboarding(eye: false, water: true, pomodoro: false, autoClicker: true)

        XCTAssertFalse(state.needsOnboarding)
        XCTAssertEqual(state.enabledHabits, [.water])
        XCTAssertTrue(state.settings.autoClickerEnabled)
        XCTAssertTrue(state.autoClicker.isEnabled)

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
        XCTAssertFalse(reloaded.eyeEnabled)
        XCTAssertTrue(reloaded.waterEnabled)
        XCTAssertFalse(reloaded.pomodoroEnabled)
        XCTAssertTrue(reloaded.autoClickerEnabled)
    }

    func testDisablingAutoClickerStopsActiveAutomation() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let poster = RecordingPoster()
        let state = makeState(defaults: defaults, poster: poster, trusted: true)
        defer { state.invalidate() }

        state.completeOnboarding(eye: false, water: false, pomodoro: false, autoClicker: true)
        state.autoClicker.startDelaySeconds = 0
        state.autoClicker.mouseIntervalMs = 10
        state.autoClicker.start()

        waitUntil { state.autoClicker.isRunning && poster.eventCount >= 2 }
        XCTAssertTrue(state.autoClicker.isRunning)

        defaults.set(false, forKey: AppSettings.Key.autoClickerEnabled)
        state.reloadSettings()

        XCTAssertFalse(state.autoClicker.isEnabled)
        XCTAssertFalse(state.autoClicker.isRunning)
    }

    func testScreenLockStopsAutoClickerAndUnlockDoesNotResumeIt() {
        let (defaults, suiteName) = makeTestDefaults()
        let distributed = NotificationCenter()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let poster = RecordingPoster()
        let state = makeState(defaults: defaults, distributedCenter: distributed, poster: poster, trusted: true)
        defer { state.invalidate() }

        state.completeOnboarding(eye: true, water: false, pomodoro: false, autoClicker: true)
        state.autoClicker.startDelaySeconds = 0
        state.autoClicker.mouseIntervalMs = 10
        state.autoClicker.start()

        waitUntil { state.autoClicker.isRunning && poster.eventCount >= 2 }
        XCTAssertTrue(state.autoClicker.isRunning)

        distributed.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        XCTAssertFalse(state.autoClicker.isRunning)

        distributed.post(name: Notification.Name("com.apple.screenIsUnlocked"), object: nil)
        XCTAssertFalse(state.autoClicker.isRunning)
    }

    func testMenuBarPresentationReflectsAutoClickerOnlyMode() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let poster = RecordingPoster()
        let state = makeState(defaults: defaults, poster: poster, trusted: true)
        defer { state.invalidate() }

        state.completeOnboarding(eye: false, water: false, pomodoro: false, autoClicker: true)

        XCTAssertEqual(state.menuBarSymbol, AppSymbol.autoClicker)
        XCTAssertNil(state.menuBarCountdownText)

        state.autoClicker.startDelaySeconds = 0
        state.autoClicker.mouseIntervalMs = 10
        state.autoClicker.mouseRepeatsForever = false
        state.autoClicker.mouseRepeatCount = 3
        state.autoClicker.start()

        XCTAssertTrue(state.autoClicker.isRunning)
        XCTAssertEqual(state.menuBarSymbol, AppSymbol.autoClicker)

        waitUntil { !state.autoClicker.isRunning }
        XCTAssertFalse(state.autoClicker.isRunning)
        XCTAssertEqual(state.menuBarSymbol, AppSymbol.autoClicker)
        XCTAssertNil(state.menuBarCountdownText)
    }

    func testKeyCaptureIgnoresToggleKeyAndCancelsOnEscape() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = makeState(defaults: defaults)
        defer { state.invalidate() }

        state.autoClicker.startRecordingKey()
        XCTAssertTrue(state.autoClicker.isRecordingKey)

        state.autoClicker.captureKey(HotkeyManager.toggleKeyCode)
        XCTAssertTrue(state.autoClicker.isRecordingKey)
        XCTAssertNil(state.autoClicker.keyCode)
        XCTAssertNotNil(state.autoClicker.recordingHint)

        state.autoClicker.captureKey(0)
        XCTAssertFalse(state.autoClicker.isRecordingKey)
        XCTAssertEqual(state.autoClicker.keyCode, 0)
        XCTAssertNil(state.autoClicker.recordingHint)

        state.autoClicker.startRecordingKey()
        state.autoClicker.captureKey(HotkeyManager.escapeKeyCode)
        XCTAssertFalse(state.autoClicker.isRecordingKey)
        XCTAssertEqual(state.autoClicker.keyCode, 0)
    }
}
