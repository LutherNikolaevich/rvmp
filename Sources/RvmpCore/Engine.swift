import Foundation

public struct HabitEngine: Sendable {
    public private(set) var config: EngineConfig
    public private(set) var eye: TimerState
    public private(set) var water: TimerState
    public private(set) var pomodoro: TimerState
    public private(set) var pomodoroPhase: PomodoroPhase
    public private(set) var completedFocusSessions: Int
    public private(set) var isSystemPaused: Bool

    private var lastTick: Date
    private var systemPausedHabits: Set<Habit>

    public init(
        config: EngineConfig = EngineConfig(),
        now: Date = Date(),
        autostart: Bool = true
    ) {
        self.config = config
        self.eye = TimerState(isRunning: autostart, interval: config.eyeInterval)
        self.water = TimerState(isRunning: autostart, interval: config.waterInterval)
        self.pomodoro = TimerState(isRunning: autostart, interval: config.focusLength)
        self.pomodoroPhase = .focus
        self.completedFocusSessions = 0
        self.isSystemPaused = false
        self.systemPausedHabits = []
        self.lastTick = now
    }

    public var hasEnabledTimers: Bool {
        Habit.allCases.contains { state(for: $0).enabled }
    }

    public var hasRunningTimers: Bool {
        Habit.allCases.contains { state(for: $0).enabled && state(for: $0).isRunning }
    }

    public var hasPartiallyElapsedTimers: Bool {
        let hasElapsed = Habit.allCases.contains { habit in
            let timer = state(for: habit)
            return timer.enabled && abs(timer.remaining - timer.interval) > 0.001
        }
        return hasElapsed || (pomodoro.enabled && pomodoroPhase != .focus)
    }

    public var nextEventInterval: TimeInterval? {
        let running = Habit.allCases
            .map { state(for: $0) }
            .filter { $0.enabled && $0.isRunning }
        return running.map(\.remaining).min().map { max(0, $0) }
    }

    public var nextDue: Habit? {
        let enabled = Habit.allCases.filter { state(for: $0).enabled }
        let running = enabled.filter { state(for: $0).isRunning }
        let pool = running.isEmpty ? enabled : running
        return pool.min { state(for: $0).remaining < state(for: $1).remaining }
    }

    public func menuBarHabit(for mode: MenuBarDisplayMode) -> Habit? {
        guard hasRunningTimers else { return nil }
        if let pinned = mode.pinnedHabit {
            let timer = state(for: pinned)
            if timer.enabled && timer.isRunning {
                return pinned
            }
        }
        return nextDue
    }

    public func state(for habit: Habit) -> TimerState {
        switch habit {
        case .eye:
            return eye
        case .water:
            return water
        case .pomodoro:
            return pomodoro
        }
    }

    public mutating func syncClock(to now: Date) {
        lastTick = now
    }

    public mutating func tick(now: Date, maxStep: TimeInterval = 5) -> [HabitEvent] {
        let cap = max(0, maxStep)
        let elapsed = max(0, min(now.timeIntervalSince(lastTick), cap))
        lastTick = now
        guard elapsed > 0 else { return [] }

        var events: [HabitEvent] = []
        if let event = advance(.eye, by: elapsed) {
            events.append(event)
        }
        if let event = advance(.water, by: elapsed) {
            events.append(event)
        }
        if let event = advance(.pomodoro, by: elapsed) {
            events.append(event)
        }
        return events
    }

    public mutating func pause(_ habit: Habit) {
        update(habit) { $0.isRunning = false }
    }

    public mutating func resume(_ habit: Habit) {
        update(habit) { timer in
            guard timer.enabled else { return }
            if timer.remaining <= 0 {
                timer.remaining = timer.interval
            }
            timer.isRunning = true
        }
    }

    public mutating func toggle(_ habit: Habit) {
        if state(for: habit).isRunning {
            pause(habit)
        } else {
            resume(habit)
        }
    }

    public mutating func pauseAll() {
        for habit in Habit.allCases {
            pause(habit)
        }
    }

    public mutating func resumeAll() {
        for habit in Habit.allCases {
            resume(habit)
        }
    }

    public mutating func resetAll() {
        eye.interval = config.eyeInterval
        eye.remaining = eye.interval
        eye.isRunning = false

        water.interval = config.waterInterval
        water.remaining = water.interval
        water.isRunning = false

        pomodoroPhase = .focus
        pomodoro.interval = config.focusLength
        pomodoro.remaining = pomodoro.interval
        pomodoro.isRunning = false

        isSystemPaused = false
        systemPausedHabits = []
    }

    public mutating func startAll(customMinutes: [Habit: TimeInterval] = [:]) {
        if eye.enabled {
            eye.interval = duration(customMinutes[.eye], fallback: config.eyeInterval)
            eye.remaining = eye.interval
            eye.isRunning = true
        }
        if water.enabled {
            water.interval = duration(customMinutes[.water], fallback: config.waterInterval)
            water.remaining = water.interval
            water.isRunning = true
        }
        if pomodoro.enabled {
            if let minutes = customMinutes[.pomodoro] {
                pomodoroPhase = .focus
                pomodoro.interval = duration(minutes, fallback: config.focusLength)
            } else {
                pomodoro.interval = config.duration(for: pomodoroPhase)
            }
            pomodoro.remaining = pomodoro.interval
            pomodoro.isRunning = true
        }
    }

    public mutating func setEnabled(_ enabled: Bool, for habit: Habit) {
        guard state(for: habit).enabled != enabled else { return }
        update(habit) { timer in
            timer.enabled = enabled
            if enabled {
                timer.remaining = timer.interval
            }
            timer.isRunning = false
        }
    }

    public mutating func snooze(_ habit: Habit, by seconds: TimeInterval = 10 * 60) {
        update(habit) { timer in
            timer.remaining = max(0, timer.remaining) + seconds
        }
    }

    public mutating func snoozeAll(by seconds: TimeInterval = 10 * 60) {
        for habit in Habit.allCases where state(for: habit).enabled {
            snooze(habit, by: seconds)
        }
    }

    public mutating func skip(_ habit: Habit) {
        switch habit {
        case .eye:
            eye.remaining = eye.interval
        case .water:
            water.remaining = water.interval
        case .pomodoro:
            let ended = pomodoroPhase
            advancePhase(after: ended, completed: false, natural: false)
        }
    }

    @discardableResult
    public mutating func fire(_ habit: Habit) -> HabitEvent? {
        switch habit {
        case .eye:
            guard eye.enabled else { return nil }
            eye.remaining = eye.interval
            return .eyeDue
        case .water:
            guard water.enabled else { return nil }
            water.remaining = water.interval
            return .waterDue
        case .pomodoro:
            return nil
        }
    }

    public mutating func pauseForSystem(now: Date? = nil) {
        guard !isSystemPaused else { return }
        if let now {
            lastTick = now
        }
        systemPausedHabits = Set(
            Habit.allCases.filter { state(for: $0).enabled && state(for: $0).isRunning }
        )
        for habit in systemPausedHabits {
            pause(habit)
        }
        isSystemPaused = true
    }

    public mutating func resumeAfterSystem(now: Date? = nil) {
        guard isSystemPaused else { return }
        if let now {
            lastTick = now
        }
        let habits = systemPausedHabits
        systemPausedHabits = []
        isSystemPaused = false
        for habit in habits {
            resume(habit)
        }
    }

    public mutating func apply(_ newConfig: EngineConfig) {
        guard newConfig != config else { return }
        let old = config
        config = newConfig

        if old.eyeInterval != newConfig.eyeInterval {
            resize(&eye, oldInterval: old.eyeInterval, newInterval: newConfig.eyeInterval)
        }
        if old.waterInterval != newConfig.waterInterval {
            resize(&water, oldInterval: old.waterInterval, newInterval: newConfig.waterInterval)
        }

        let oldPhaseLength = old.duration(for: pomodoroPhase)
        let newPhaseLength = newConfig.duration(for: pomodoroPhase)
        if oldPhaseLength != newPhaseLength {
            resize(&pomodoro, oldInterval: oldPhaseLength, newInterval: newPhaseLength)
        }
    }

    private mutating func advance(_ habit: Habit, by elapsed: TimeInterval) -> HabitEvent? {
        switch habit {
        case .eye:
            guard eye.enabled, eye.isRunning else { return nil }
            eye.remaining -= elapsed
            guard eye.remaining <= 0 else { return nil }
            eye.remaining = eye.interval
            return .eyeDue

        case .water:
            guard water.enabled, water.isRunning else { return nil }
            water.remaining -= elapsed
            guard water.remaining <= 0 else { return nil }
            water.remaining = water.interval
            return .waterDue

        case .pomodoro:
            guard pomodoro.enabled, pomodoro.isRunning else { return nil }
            pomodoro.remaining -= elapsed
            guard pomodoro.remaining <= 0 else { return nil }
            let ended = pomodoroPhase
            advancePhase(after: ended, completed: true, natural: true)
            if !config.autoStartNextPhase {
                pomodoro.isRunning = false
            }
            return .pomodoroPhaseEnded(ended)
        }
    }

    private mutating func advancePhase(
        after phase: PomodoroPhase,
        completed: Bool,
        natural: Bool
    ) {
        switch phase {
        case .focus:
            if completed {
                completedFocusSessions += 1
            }
            if natural {
                let every = max(1, config.longBreakEvery)
                pomodoroPhase = completedFocusSessions % every == 0 ? .longBreak : .shortBreak
            } else {
                pomodoroPhase = .shortBreak
            }
        case .shortBreak, .longBreak:
            pomodoroPhase = .focus
        }
        pomodoro.interval = config.duration(for: pomodoroPhase)
        pomodoro.remaining = pomodoro.interval
    }

    private mutating func update(_ habit: Habit, _ change: (inout TimerState) -> Void) {
        switch habit {
        case .eye:
            change(&eye)
        case .water:
            change(&water)
        case .pomodoro:
            change(&pomodoro)
        }
    }

    private func duration(_ minutes: TimeInterval?, fallback: TimeInterval) -> TimeInterval {
        guard let minutes else { return fallback }
        return max(1, minutes) * 60
    }

    private func resize(
        _ timer: inout TimerState,
        oldInterval: TimeInterval,
        newInterval: TimeInterval
    ) {
        let isFull = abs(timer.remaining - oldInterval) < 0.001
        timer.remaining = isFull ? newInterval : min(timer.remaining, newInterval)
        timer.interval = newInterval
    }
}
