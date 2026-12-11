public enum AppSymbol {
    public static let eye = "eye.fill"
    public static let water = "drop.fill"
    public static let focus = "stopwatch.fill"
    public static let restBreak = "cup.and.saucer.fill"

    public static let idle = "hourglass.bottomhalf.filled"
    public static let play = "play.fill"
    public static let pause = "pause.fill"
    public static let skip = "forward.end.fill"
    public static let reset = "arrow.counterclockwise.circle.fill"
    public static let breakNow = "eye.fill"
    public static let custom = "slider.horizontal.3"
    public static let snooze = "moon.zzz.fill"
    public static let settings = "gearshape.fill"
    public static let quit = "power"
    public static let notification = "bell.badge.fill"

    public static let all: [String] = [
        eye, water, focus, restBreak,
        idle, play, pause, skip, reset, breakNow,
        custom, snooze, settings, quit, notification
    ]

    public static func habit(_ habit: Habit, pomodoroPhase: PomodoroPhase = .focus) -> String {
        switch habit {
        case .eye:
            return eye
        case .water:
            return water
        case .pomodoro:
            switch pomodoroPhase {
            case .focus:
                return focus
            case .shortBreak, .longBreak:
                return restBreak
            }
        }
    }
}
