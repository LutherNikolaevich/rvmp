import Foundation

public enum Habit: String, CaseIterable, Codable, Sendable {
    case eye
    case water
    case pomodoro
}

public enum AppFeature: String, CaseIterable, Codable, Identifiable, Sendable {
    case eye
    case water
    case pomodoro

    public var id: String { rawValue }
}

public enum MenuBarDisplayMode: String, CaseIterable, Codable, Sendable {
    case nextDue
    case eye
    case water
    case pomodoro

    public var pinnedHabit: Habit? {
        switch self {
        case .nextDue:
            return nil
        case .eye:
            return .eye
        case .water:
            return .water
        case .pomodoro:
            return .pomodoro
        }
    }
}

public enum PomodoroPhase: String, Codable, Sendable {
    case focus
    case shortBreak
    case longBreak
}

public enum HabitEvent: Equatable, Sendable {
    case eyeDue
    case waterDue
    case pomodoroPhaseEnded(PomodoroPhase)
}

public struct TimerState: Equatable, Sendable {
    public var enabled: Bool
    public var isRunning: Bool
    public var interval: TimeInterval
    public var remaining: TimeInterval

    public init(
        enabled: Bool = true,
        isRunning: Bool = false,
        interval: TimeInterval,
        remaining: TimeInterval? = nil
    ) {
        self.enabled = enabled
        self.isRunning = isRunning
        self.interval = interval
        self.remaining = remaining ?? interval
    }
}

public struct EngineConfig: Equatable, Sendable {
    public var eyeInterval: TimeInterval
    public var waterInterval: TimeInterval
    public var focusLength: TimeInterval
    public var shortBreakLength: TimeInterval
    public var longBreakLength: TimeInterval
    public var longBreakEvery: Int
    public var autoStartNextPhase: Bool

    public init(
        eyeInterval: TimeInterval = 20 * 60,
        waterInterval: TimeInterval = 45 * 60,
        focusLength: TimeInterval = 25 * 60,
        shortBreakLength: TimeInterval = 5 * 60,
        longBreakLength: TimeInterval = 15 * 60,
        longBreakEvery: Int = 4,
        autoStartNextPhase: Bool = false
    ) {
        self.eyeInterval = eyeInterval
        self.waterInterval = waterInterval
        self.focusLength = focusLength
        self.shortBreakLength = shortBreakLength
        self.longBreakLength = longBreakLength
        self.longBreakEvery = longBreakEvery
        self.autoStartNextPhase = autoStartNextPhase
    }

    public func duration(for phase: PomodoroPhase) -> TimeInterval {
        switch phase {
        case .focus:
            return focusLength
        case .shortBreak:
            return shortBreakLength
        case .longBreak:
            return longBreakLength
        }
    }
}

public enum CountdownFormatter {
    public static func string(from seconds: TimeInterval) -> String {
        let safeSeconds: TimeInterval
        if seconds.isFinite && seconds > 0 {
            safeSeconds = seconds
        } else {
            safeSeconds = 0
        }
        let rounded = safeSeconds.rounded(.up)
        let total = rounded >= Double(Int.max) ? Int.max : Int(rounded)
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
