import XCTest
@testable import RvmpCore

final class EngineTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func makeEngine(
        config: EngineConfig = EngineConfig(),
        now: Date? = nil,
        autostart: Bool = true
    ) -> HabitEngine {
        HabitEngine(config: config, now: now ?? start, autostart: autostart)
    }

    private func tick(
        _ engine: inout HabitEngine,
        _ now: inout Date,
        by seconds: TimeInterval
    ) -> [HabitEvent] {
        var remaining = seconds
        var events: [HabitEvent] = []
        while remaining > 0 {
            let step = min(remaining, 5)
            now = now.addingTimeInterval(step)
            events.append(contentsOf: engine.tick(now: now))
            remaining -= step
        }
        return events
    }

    func testTickDecrementsRunningTimersByElapsedTime() {
        var engine = makeEngine()
        var now = start

        let events = tick(&engine, &now, by: 10)

        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(engine.eye.remaining, 20 * 60 - 10)
        XCTAssertEqual(engine.water.remaining, 45 * 60 - 10)
        XCTAssertEqual(engine.pomodoro.remaining, 25 * 60 - 10)
    }

    func testTickCapsSingleStepAtFiveSeconds() {
        var engine = makeEngine()

        _ = engine.tick(now: start.addingTimeInterval(60))

        XCTAssertEqual(engine.eye.remaining, 20 * 60 - 5)
        XCTAssertEqual(engine.water.remaining, 45 * 60 - 5)
        XCTAssertEqual(engine.pomodoro.remaining, 25 * 60 - 5)
    }

    func testEyeDueResetsAndDoesNotBurst() {
        var engine = makeEngine(config: EngineConfig(eyeInterval: 3))
        var now = start

        let events = tick(&engine, &now, by: 3)

        XCTAssertEqual(events, [.eyeDue])
        XCTAssertEqual(engine.eye.remaining, 3)
        XCTAssertEqual(engine.water.remaining, 45 * 60 - 3)
    }

    func testWaterDueFiresOnce() {
        var engine = makeEngine(config: EngineConfig(waterInterval: 4))
        var now = start

        let events = tick(&engine, &now, by: 4)

        XCTAssertEqual(events, [.waterDue])
        XCTAssertEqual(engine.water.remaining, 4)

        let next = tick(&engine, &now, by: 1)
        XCTAssertTrue(next.isEmpty)
    }

    func testPomodoroFollowsFocusBreakCycle() {
        var engine = makeEngine(
            config: EngineConfig(
                focusLength: 10,
                shortBreakLength: 3,
                longBreakLength: 7,
                longBreakEvery: 4,
                autoStartNextPhase: true
            )
        )
        var now = start

        XCTAssertEqual(tick(&engine, &now, by: 10), [.pomodoroPhaseEnded(.focus)])
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertEqual(engine.completedFocusSessions, 1)
        XCTAssertEqual(engine.pomodoro.remaining, 3)

        XCTAssertEqual(tick(&engine, &now, by: 3), [.pomodoroPhaseEnded(.shortBreak)])
        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertEqual(engine.completedFocusSessions, 1)
        XCTAssertEqual(engine.pomodoro.remaining, 10)
    }

    func testLongBreakAfterFourthCompletedFocus() {
        var engine = makeEngine(
            config: EngineConfig(
                focusLength: 10,
                shortBreakLength: 3,
                longBreakLength: 7,
                longBreakEvery: 4,
                autoStartNextPhase: true
            )
        )
        var now = start

        for _ in 0..<3 {
            _ = tick(&engine, &now, by: 10)
            XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
            _ = tick(&engine, &now, by: 3)
            XCTAssertEqual(engine.pomodoroPhase, .focus)
        }

        _ = tick(&engine, &now, by: 10)

        XCTAssertEqual(engine.completedFocusSessions, 4)
        XCTAssertEqual(engine.pomodoroPhase, .longBreak)
        XCTAssertEqual(engine.pomodoro.remaining, 7)

        _ = tick(&engine, &now, by: 7)
        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertEqual(engine.completedFocusSessions, 4)
    }

    func testPhaseEndPausesWhenAutoStartDisabled() {
        var engine = makeEngine(
            config: EngineConfig(
                focusLength: 2,
                shortBreakLength: 4,
                autoStartNextPhase: false
            )
        )
        var now = start

        _ = tick(&engine, &now, by: 2)

        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertEqual(engine.pomodoro.remaining, 4)
        XCTAssertFalse(engine.pomodoro.isRunning)

        engine.resume(.pomodoro)
        _ = tick(&engine, &now, by: 4)

        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertFalse(engine.pomodoro.isRunning)
    }

    func testPauseKeepsRemainingAndResumeContinues() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)
        engine.pause(.eye)
        let paused = engine.eye.remaining

        _ = tick(&engine, &now, by: 5)
        XCTAssertEqual(engine.eye.remaining, paused)
        XCTAssertFalse(engine.eye.isRunning)

        engine.resume(.eye)
        _ = tick(&engine, &now, by: 2)
        XCTAssertEqual(engine.eye.remaining, paused - 2)
        XCTAssertTrue(engine.eye.isRunning)
    }

    func testPomodoroPauseKeepsPhase() {
        var engine = makeEngine(
            config: EngineConfig(focusLength: 5, autoStartNextPhase: true)
        )
        var now = start

        _ = tick(&engine, &now, by: 5)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)

        engine.pause(.pomodoro)
        _ = tick(&engine, &now, by: 5)

        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertFalse(engine.pomodoro.isRunning)
    }

    func testSnoozePushesRemainingForward() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)
        let before = engine.water.remaining
        engine.snooze(.water)

        XCTAssertEqual(engine.water.remaining, before + 10 * 60)
        XCTAssertTrue(engine.water.isRunning)
    }

    func testSnoozeAllOnlyAffectsEnabledTimers() {
        var engine = makeEngine()
        engine.setEnabled(false, for: .water)

        engine.snoozeAll()

        XCTAssertEqual(engine.eye.remaining, 20 * 60 + 600)
        XCTAssertEqual(engine.water.remaining, 45 * 60)
        XCTAssertEqual(engine.pomodoro.remaining, 25 * 60 + 600)
    }

    func testSkipRestartsEyeAndWaterIntervals() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)
        engine.skip(.eye)
        engine.skip(.water)

        XCTAssertEqual(engine.eye.remaining, 20 * 60)
        XCTAssertEqual(engine.water.remaining, 45 * 60)
        XCTAssertTrue(engine.eye.isRunning)
    }

    func testSkipPomodoroFocusGoesToShortBreakWithoutCounting() {
        var engine = makeEngine(
            config: EngineConfig(focusLength: 10, shortBreakLength: 3),
            now: start
        )

        engine.skip(.pomodoro)

        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertEqual(engine.pomodoro.remaining, 3)
        XCTAssertEqual(engine.completedFocusSessions, 0)
        XCTAssertTrue(engine.pomodoro.isRunning)
    }

    func testSkipPomodoroBreakReturnsToFocus() {
        var engine = makeEngine(
            config: EngineConfig(focusLength: 2, shortBreakLength: 3, autoStartNextPhase: true)
        )
        var now = start

        _ = tick(&engine, &now, by: 2)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)

        engine.skip(.pomodoro)

        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertEqual(engine.completedFocusSessions, 1)
        XCTAssertEqual(engine.pomodoro.remaining, 2)
    }

    func testSkipWhilePausedStaysPaused() {
        var engine = makeEngine()
        engine.pause(.pomodoro)

        engine.skip(.pomodoro)

        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertFalse(engine.pomodoro.isRunning)
    }

    func testPauseAllAndResumeAll() {
        var engine = makeEngine()
        engine.pause(.water)

        engine.pauseAll()

        XCTAssertFalse(engine.eye.isRunning)
        XCTAssertFalse(engine.water.isRunning)
        XCTAssertFalse(engine.pomodoro.isRunning)

        engine.resumeAll()

        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertTrue(engine.water.isRunning)
        XCTAssertTrue(engine.pomodoro.isRunning)
    }

    func testResumeAllLeavesDisabledTimersOff() {
        var engine = makeEngine()
        engine.setEnabled(false, for: .water)

        engine.resumeAll()

        XCTAssertFalse(engine.water.isRunning)
        XCTAssertFalse(engine.water.enabled)
    }

    func testSystemPauseResumesOnlyPreviouslyRunningTimers() {
        var engine = makeEngine()
        var now = start
        engine.pause(.water)

        engine.pauseForSystem()

        XCTAssertTrue(engine.isSystemPaused)
        XCTAssertFalse(engine.eye.isRunning)
        XCTAssertFalse(engine.water.isRunning)
        XCTAssertFalse(engine.pomodoro.isRunning)

        let remaining = engine.eye.remaining
        _ = tick(&engine, &now, by: 5)
        XCTAssertEqual(engine.eye.remaining, remaining)

        engine.resumeAfterSystem()

        XCTAssertFalse(engine.isSystemPaused)
        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertFalse(engine.water.isRunning)
        XCTAssertTrue(engine.pomodoro.isRunning)
    }

    func testSystemResumeReanchorsWithoutCountingSleepGap() {
        var engine = makeEngine()
        var now = start
        engine.pauseForSystem(now: now)
        let remaining = engine.eye.remaining

        now = now.addingTimeInterval(3600)
        engine.resumeAfterSystem(now: now)

        XCTAssertEqual(engine.eye.remaining, remaining)

        _ = tick(&engine, &now, by: 1)
        XCTAssertEqual(engine.eye.remaining, remaining - 1)
    }

    func testNestedSystemPauseKeepsOriginalSet() {
        var engine = makeEngine()
        engine.pause(.water)

        engine.pauseForSystem()
        engine.pauseForSystem()
        engine.resumeAfterSystem()

        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertFalse(engine.water.isRunning)
        XCTAssertTrue(engine.pomodoro.isRunning)

        engine.resumeAfterSystem()
        XCTAssertFalse(engine.isSystemPaused)
        XCTAssertFalse(engine.water.isRunning)
    }

    func testDisabledTimerDoesNotAdvance() {
        var engine = makeEngine()
        var now = start
        engine.setEnabled(false, for: .eye)

        _ = tick(&engine, &now, by: 5)

        XCTAssertEqual(engine.eye.remaining, 20 * 60)
        XCTAssertFalse(engine.eye.isRunning)

        engine.setEnabled(true, for: .eye)
        XCTAssertEqual(engine.eye.remaining, 20 * 60)
        XCTAssertFalse(engine.eye.isRunning)
    }

    func testSetEnabledIsIdempotent() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)
        engine.setEnabled(true, for: .eye)

        XCTAssertEqual(engine.eye.remaining, 20 * 60 - 5)
        XCTAssertTrue(engine.eye.isRunning)
    }

    func testApplyConfigResizesFullTimers() {
        var engine = makeEngine()

        engine.apply(EngineConfig(eyeInterval: 600))

        XCTAssertEqual(engine.eye.interval, 600)
        XCTAssertEqual(engine.eye.remaining, 600)
        XCTAssertEqual(engine.water.remaining, 45 * 60)
    }

    func testApplyShorterIntervalClampsRemaining() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)
        engine.apply(EngineConfig(eyeInterval: 60))

        XCTAssertEqual(engine.eye.interval, 60)
        XCTAssertEqual(engine.eye.remaining, 60)
    }

    func testApplyConfigUpdatesPomodoroPhaseLength() {
        var engine = makeEngine(
            config: EngineConfig(focusLength: 5, shortBreakLength: 2, autoStartNextPhase: true)
        )
        var now = start
        _ = tick(&engine, &now, by: 5)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)

        engine.apply(
            EngineConfig(focusLength: 5, shortBreakLength: 4, autoStartNextPhase: true)
        )

        XCTAssertEqual(engine.pomodoro.interval, 4)
        XCTAssertEqual(engine.pomodoro.remaining, 4)
    }

    func testNextDueChoosesSmallestRemainingEnabledTimer() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 30,
                waterInterval: 10,
                focusLength: 20
            )
        )

        XCTAssertEqual(engine.nextDue, .water)

        engine.setEnabled(false, for: .water)
        XCTAssertEqual(engine.nextDue, .pomodoro)

        engine.setEnabled(false, for: .pomodoro)
        XCTAssertEqual(engine.nextDue, .eye)

        engine.setEnabled(false, for: .eye)
        XCTAssertNil(engine.nextDue)
        XCTAssertFalse(engine.hasEnabledTimers)
    }

    func testNextDuePrefersRunningTimerOverPaused() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 30,
                waterInterval: 10,
                focusLength: 20
            )
        )
        engine.pause(.water)

        XCTAssertEqual(engine.nextDue, .pomodoro)

        engine.pause(.pomodoro)
        XCTAssertEqual(engine.nextDue, .eye)
    }

    func testNextDueFallsBackToPausedTimerWhenNothingRuns() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 30,
                waterInterval: 10,
                focusLength: 20
            )
        )
        engine.pauseAll()

        XCTAssertEqual(engine.nextDue, .water)
    }

    func testLongBreakEverySecondCompletedFocus() {
        var engine = makeEngine(
            config: EngineConfig(
                focusLength: 10,
                shortBreakLength: 3,
                longBreakLength: 7,
                longBreakEvery: 2,
                autoStartNextPhase: true
            )
        )
        var now = start

        _ = tick(&engine, &now, by: 10)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        _ = tick(&engine, &now, by: 3)
        XCTAssertEqual(engine.pomodoroPhase, .focus)

        _ = tick(&engine, &now, by: 10)
        XCTAssertEqual(engine.completedFocusSessions, 2)
        XCTAssertEqual(engine.pomodoroPhase, .longBreak)
    }

    func testFireEyeResetsAndReportsEvent() {
        var engine = makeEngine()
        var now = start
        _ = tick(&engine, &now, by: 5)

        let event = engine.fire(.eye)

        XCTAssertEqual(event, .eyeDue)
        XCTAssertEqual(engine.eye.remaining, 20 * 60)
    }

    func testFireDisabledHabitReturnsNil() {
        var engine = makeEngine()
        engine.setEnabled(false, for: .eye)

        XCTAssertNil(engine.fire(.eye))
    }

    func testTimeGoingBackwardsDoesNotAdvance() {
        var engine = makeEngine()
        var now = start
        _ = tick(&engine, &now, by: 5)

        let remaining = engine.eye.remaining
        now = now.addingTimeInterval(-30)
        let events = engine.tick(now: now)

        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(engine.eye.remaining, remaining)
    }

    func testAutostartDisabledLoadsTimersPausedAtFullInterval() {
        let engine = makeEngine(autostart: false)

        for habit in Habit.allCases {
            let timer = engine.state(for: habit)
            XCTAssertFalse(timer.isRunning)
            XCTAssertEqual(timer.remaining, timer.interval)
        }
        XCTAssertFalse(engine.hasRunningTimers)
    }

    func testEnablingHabitDoesNotStartIt() {
        var engine = makeEngine()
        engine.setEnabled(false, for: .eye)

        engine.setEnabled(true, for: .eye)

        XCTAssertTrue(engine.eye.enabled)
        XCTAssertFalse(engine.eye.isRunning)
        XCTAssertEqual(engine.eye.remaining, 20 * 60)
    }

    func testStartAllUsesConfiguredIntervals() {
        var engine = makeEngine(
            config: EngineConfig(eyeInterval: 30, waterInterval: 10, focusLength: 20),
            autostart: false
        )

        engine.startAll()

        XCTAssertEqual(engine.eye.interval, 30)
        XCTAssertEqual(engine.eye.remaining, 30)
        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertEqual(engine.water.interval, 10)
        XCTAssertEqual(engine.water.remaining, 10)
        XCTAssertTrue(engine.water.isRunning)
        XCTAssertEqual(engine.pomodoro.interval, 20)
        XCTAssertEqual(engine.pomodoro.remaining, 20)
        XCTAssertTrue(engine.pomodoro.isRunning)
    }

    func testStartAllAppliesCustomOverrides() {
        var engine = makeEngine(
            config: EngineConfig(eyeInterval: 60, waterInterval: 120, focusLength: 300),
            autostart: false
        )

        engine.startAll(customMinutes: [.eye: 3, .water: 7, .pomodoro: 11])

        XCTAssertEqual(engine.eye.interval, 180)
        XCTAssertEqual(engine.eye.remaining, 180)
        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertEqual(engine.water.interval, 420)
        XCTAssertEqual(engine.water.remaining, 420)
        XCTAssertTrue(engine.water.isRunning)
        XCTAssertEqual(engine.pomodoro.interval, 660)
        XCTAssertEqual(engine.pomodoro.remaining, 660)
        XCTAssertTrue(engine.pomodoro.isRunning)
        XCTAssertEqual(engine.pomodoroPhase, .focus)
    }

    func testCustomStartForcesPomodoroFocusAndKeepsCompletedSessions() {
        var engine = makeEngine(
            config: EngineConfig(
                focusLength: 2,
                shortBreakLength: 4,
                autoStartNextPhase: true
            )
        )
        var now = start
        _ = tick(&engine, &now, by: 2)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)
        XCTAssertEqual(engine.completedFocusSessions, 1)

        engine.startAll(customMinutes: [.pomodoro: 11])

        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertEqual(engine.pomodoro.interval, 660)
        XCTAssertEqual(engine.pomodoro.remaining, 660)
        XCTAssertTrue(engine.pomodoro.isRunning)
        XCTAssertEqual(engine.completedFocusSessions, 1)
    }

    func testStartAllSkipsDisabledHabits() {
        var engine = makeEngine(autostart: false)
        engine.setEnabled(false, for: .water)

        engine.startAll()

        XCTAssertFalse(engine.water.isRunning)
        XCTAssertEqual(engine.water.remaining, 45 * 60)
        XCTAssertTrue(engine.eye.isRunning)
        XCTAssertTrue(engine.pomodoro.isRunning)
    }

    func testProgressReflectsElapsedTime() {
        var engine = makeEngine()
        var now = start

        _ = tick(&engine, &now, by: 5)

        XCTAssertEqual(engine.eye.progress, 5.0 / (20 * 60), accuracy: 0.0001)
    }

    func testHasPartiallyElapsedTimersReflectsPausedProgressAndPhase() {
        var engine = makeEngine(autostart: false)
        XCTAssertFalse(engine.hasPartiallyElapsedTimers)

        engine.resume(.eye)
        var now = start
        _ = tick(&engine, &now, by: 5)
        engine.pause(.eye)
        XCTAssertTrue(engine.hasPartiallyElapsedTimers)

        engine.setEnabled(false, for: .eye)
        XCTAssertFalse(engine.hasPartiallyElapsedTimers)

        engine.snooze(.water)
        XCTAssertTrue(engine.hasPartiallyElapsedTimers)

        var phaseEngine = makeEngine(
            config: EngineConfig(focusLength: 5, shortBreakLength: 3, autoStartNextPhase: false)
        )
        var phaseNow = start
        _ = tick(&phaseEngine, &phaseNow, by: 5)
        XCTAssertEqual(phaseEngine.pomodoroPhase, .shortBreak)
        XCTAssertTrue(phaseEngine.hasPartiallyElapsedTimers)
    }

    func testResetAllRestoresConfiguredIntervalsAndFocusWhilePreservingEnabledAndCount() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 20 * 60,
                waterInterval: 45 * 60,
                focusLength: 25 * 60,
                shortBreakLength: 5 * 60,
                autoStartNextPhase: true
            ),
            autostart: false
        )
        engine.setEnabled(false, for: .water)
        engine.startAll(customMinutes: [.eye: 3, .pomodoro: 1])
        var now = start
        _ = tick(&engine, &now, by: 60)
        XCTAssertEqual(engine.completedFocusSessions, 1)
        XCTAssertEqual(engine.pomodoroPhase, .shortBreak)

        engine.pauseForSystem(now: now)
        engine.resetAll()

        XCTAssertFalse(engine.hasRunningTimers)
        XCTAssertFalse(engine.hasPartiallyElapsedTimers)
        XCTAssertFalse(engine.isSystemPaused)
        XCTAssertEqual(engine.eye.interval, 20 * 60)
        XCTAssertEqual(engine.eye.remaining, 20 * 60)
        XCTAssertTrue(engine.eye.enabled)
        XCTAssertFalse(engine.water.enabled)
        XCTAssertEqual(engine.water.interval, 45 * 60)
        XCTAssertEqual(engine.water.remaining, 45 * 60)
        XCTAssertEqual(engine.pomodoroPhase, .focus)
        XCTAssertEqual(engine.pomodoro.interval, 25 * 60)
        XCTAssertEqual(engine.pomodoro.remaining, 25 * 60)
        XCTAssertEqual(engine.completedFocusSessions, 1)
    }

    func testMenuBarHabitReturnsNilWhenAllPaused() {
        let engine = makeEngine(autostart: false)

        for mode in MenuBarDisplayMode.allCases {
            XCTAssertNil(engine.menuBarHabit(for: mode))
        }
    }

    func testMenuBarHabitPrefersPinnedRunningHabitAndFallsBackToNextDue() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 30,
                waterInterval: 10,
                focusLength: 20
            )
        )

        XCTAssertEqual(engine.menuBarHabit(for: .nextDue), .water)
        XCTAssertEqual(engine.menuBarHabit(for: .pomodoro), .pomodoro)
        XCTAssertEqual(engine.menuBarHabit(for: .eye), .eye)

        engine.pause(.pomodoro)
        XCTAssertEqual(engine.menuBarHabit(for: .pomodoro), .water)

        engine.resume(.pomodoro)
        engine.setEnabled(false, for: .pomodoro)
        XCTAssertEqual(engine.menuBarHabit(for: .pomodoro), .water)
    }

    func testTickWithDeadlineMaxStepFiresFullIntervalInOneCall() {
        var engine = makeEngine(
            config: EngineConfig(
                eyeInterval: 20 * 60,
                waterInterval: 45 * 60,
                focusLength: 25 * 60
            )
        )

        let events = engine.tick(now: start.addingTimeInterval(20 * 60), maxStep: 20 * 60 + 5)

        XCTAssertEqual(events, [.eyeDue])
        XCTAssertEqual(engine.eye.remaining, 20 * 60)
        XCTAssertEqual(engine.water.remaining, 25 * 60)
        XCTAssertEqual(engine.pomodoro.remaining, 5 * 60)
    }

    func testNextEventIntervalReflectsRunningMinimumAndSyncClockReanchors() {
        var engine = makeEngine(
            config: EngineConfig(eyeInterval: 300, waterInterval: 600, focusLength: 900),
            autostart: false
        )
        XCTAssertNil(engine.nextEventInterval)

        engine.resume(.water)
        engine.resume(.pomodoro)
        XCTAssertEqual(engine.nextEventInterval, 600)

        engine.syncClock(to: start.addingTimeInterval(120))
        let events = engine.tick(now: start.addingTimeInterval(125), maxStep: 5)
        XCTAssertTrue(events.isEmpty)
        XCTAssertEqual(engine.water.remaining, 595)
    }
}

final class CountdownFormatterTests: XCTestCase {
    func testFormatsMinutesAndSeconds() {
        XCTAssertEqual(CountdownFormatter.string(from: 0), "00:00")
        XCTAssertEqual(CountdownFormatter.string(from: 5), "00:05")
        XCTAssertEqual(CountdownFormatter.string(from: 65), "01:05")
        XCTAssertEqual(CountdownFormatter.string(from: 20 * 60), "20:00")
        XCTAssertEqual(CountdownFormatter.string(from: 59 * 60 + 59), "59:59")
    }

    func testFormatsHours() {
        XCTAssertEqual(CountdownFormatter.string(from: 3600), "1:00:00")
        XCTAssertEqual(CountdownFormatter.string(from: 3912), "1:05:12")
        XCTAssertEqual(CountdownFormatter.string(from: 65 * 60 + 12), "1:05:12")
    }

    func testRoundsUpPartialSecondsAndClampsNegative() {
        XCTAssertEqual(CountdownFormatter.string(from: 59.2), "01:00")
        XCTAssertEqual(CountdownFormatter.string(from: -10), "00:00")
    }
}
