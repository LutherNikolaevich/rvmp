import Foundation
import RvmpCore

struct AppSettings: Equatable, Sendable {
    enum Key {
        static let eyeEnabled = "eyeEnabled"
        static let eyeMinutes = "eyeMinutes"
        static let waterEnabled = "waterEnabled"
        static let waterMinutes = "waterMinutes"
        static let pomodoroEnabled = "pomodoroEnabled"
        static let focusMinutes = "focusMinutes"
        static let shortBreakMinutes = "shortBreakMinutes"
        static let longBreakMinutes = "longBreakMinutes"
        static let longBreakEvery = "longBreakEvery"
        static let eyeOverlayEnabled = "eyeOverlayEnabled"
        static let notificationSound = "notificationSound"
        static let showCountdown = "showCountdown"
        static let autoStartNextPhase = "autoStartNextPhase"
    }

    static let waterPresets: [Double] = [30, 45, 60]

    var eyeEnabled: Bool
    var eyeMinutes: Double
    var waterEnabled: Bool
    var waterMinutes: Double
    var pomodoroEnabled: Bool
    var focusMinutes: Double
    var shortBreakMinutes: Double
    var longBreakMinutes: Double
    var longBreakEvery: Int
    var eyeOverlayEnabled: Bool
    var notificationSound: Bool
    var showCountdown: Bool
    var autoStartNextPhase: Bool

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            Key.eyeEnabled: true,
            Key.eyeMinutes: 20.0,
            Key.waterEnabled: true,
            Key.waterMinutes: 45.0,
            Key.pomodoroEnabled: true,
            Key.focusMinutes: 25.0,
            Key.shortBreakMinutes: 5.0,
            Key.longBreakMinutes: 15.0,
            Key.longBreakEvery: 4,
            Key.eyeOverlayEnabled: false,
            Key.notificationSound: true,
            Key.showCountdown: true,
            Key.autoStartNextPhase: false
        ])
    }

    init(defaults: UserDefaults = .standard) {
        eyeEnabled = Self.bool(defaults, Key.eyeEnabled, default: true)
        eyeMinutes = Self.double(defaults, Key.eyeMinutes, default: 20.0)
        waterEnabled = Self.bool(defaults, Key.waterEnabled, default: true)
        waterMinutes = Self.double(defaults, Key.waterMinutes, default: 45.0)
        pomodoroEnabled = Self.bool(defaults, Key.pomodoroEnabled, default: true)
        focusMinutes = Self.double(defaults, Key.focusMinutes, default: 25.0)
        shortBreakMinutes = Self.double(defaults, Key.shortBreakMinutes, default: 5.0)
        longBreakMinutes = Self.double(defaults, Key.longBreakMinutes, default: 15.0)
        longBreakEvery = Self.integer(defaults, Key.longBreakEvery, default: 4)
        eyeOverlayEnabled = Self.bool(defaults, Key.eyeOverlayEnabled, default: false)
        notificationSound = Self.bool(defaults, Key.notificationSound, default: true)
        showCountdown = Self.bool(defaults, Key.showCountdown, default: true)
        autoStartNextPhase = Self.bool(defaults, Key.autoStartNextPhase, default: false)
    }

    private static func bool(_ defaults: UserDefaults, _ key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }

    private static func double(_ defaults: UserDefaults, _ key: String, default fallback: Double) -> Double {
        (defaults.object(forKey: key) as? NSNumber)?.doubleValue ?? fallback
    }

    private static func integer(_ defaults: UserDefaults, _ key: String, default fallback: Int) -> Int {
        (defaults.object(forKey: key) as? NSNumber)?.intValue ?? fallback
    }

    var engineConfig: EngineConfig {
        EngineConfig(
            eyeInterval: eyeMinutes * 60,
            waterInterval: waterMinutes * 60,
            focusLength: focusMinutes * 60,
            shortBreakLength: shortBreakMinutes * 60,
            longBreakLength: longBreakMinutes * 60,
            longBreakEvery: max(1, longBreakEvery),
            autoStartNextPhase: autoStartNextPhase
        )
    }
}
