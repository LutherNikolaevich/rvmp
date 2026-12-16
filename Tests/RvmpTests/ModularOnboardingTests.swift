import Foundation
import RvmpCore
import XCTest
@testable import RvmpApp

@MainActor
final class ModularOnboardingTests: XCTestCase {
    private func makeState(
        defaults: UserDefaults,
        distributedCenter: NotificationCenter = NotificationCenter()
    ) -> AppState {
        AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: distributedCenter,
            observeWorkspace: false,
            configureNotifications: false
        )
    }

    func testFreshUserDefaultsStartWithOnboardingPending() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = makeState(defaults: defaults)
        defer { state.invalidate() }

        XCTAssertTrue(state.needsOnboarding)
        XCTAssertEqual(state.enabledHabits, [.eye, .water, .pomodoro])
    }

    func testCompleteOnboardingSavesSelectionAndUpdatesEnabledModules() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = makeState(defaults: defaults)
        defer { state.invalidate() }

        state.completeOnboarding(eye: false, water: true, pomodoro: false)

        XCTAssertFalse(state.needsOnboarding)
        XCTAssertEqual(state.enabledHabits, [.water])

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
        XCTAssertFalse(reloaded.eyeEnabled)
        XCTAssertTrue(reloaded.waterEnabled)
        XCTAssertFalse(reloaded.pomodoroEnabled)
    }
}
