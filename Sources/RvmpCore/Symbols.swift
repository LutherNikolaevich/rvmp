public enum AppSymbol {
    public static let eye = "eye.fill"
    public static let water = "drop.fill"
    public static let onboarding = "sparkles"

    public static let idle = "hourglass.bottomhalf.filled"
    public static let play = "play.fill"
    public static let pause = "pause.fill"
    public static let skip = "forward.end.fill"
    public static let reset = "arrow.counterclockwise.circle.fill"
    public static let custom = "slider.horizontal.3"
    public static let snooze = "moon.zzz.fill"
    public static let settings = "gearshape.fill"
    public static let quit = "power"
    public static let notification = "bell.badge.fill"
    public static let more = "ellipsis"

    public static let all: [String] = [
        eye, water, onboarding,
        idle, play, pause, skip, reset,
        custom, snooze, settings, quit, notification, more
    ]

    public static func feature(_ feature: AppFeature) -> String {
        switch feature {
        case .eye:
            return eye
        case .water:
            return water
        }
    }

    public static func habit(_ habit: Habit) -> String {
        switch habit {
        case .eye:
            return eye
        case .water:
            return water
        }
    }
}
