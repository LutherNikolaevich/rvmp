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
        static let menuBarDisplayMode = "menuBarDisplayMode"
        static let lastCustomEyeMinutes = "lastCustomEyeMinutes"
        static let lastCustomWaterMinutes = "lastCustomWaterMinutes"
        static let lastCustomFocusMinutes = "lastCustomFocusMinutes"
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
    var menuBarDisplayMode: MenuBarDisplayMode
    var lastCustomEyeMinutes: Int?
    var lastCustomWaterMinutes: Int?
    var lastCustomFocusMinutes: Int?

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
            Key.autoStartNextPhase: false,
            Key.menuBarDisplayMode: MenuBarDisplayMode.nextDue.rawValue
        ])
    }

    init(defaults: UserDefaults = .standard) {
        eyeEnabled = Self.bool(forKey: Key.eyeEnabled, default: true, defaults: defaults)
        eyeMinutes = Self.double(forKey: Key.eyeMinutes, default: 20.0, defaults: defaults)
        waterEnabled = Self.bool(forKey: Key.waterEnabled, default: true, defaults: defaults)
        waterMinutes = Self.double(forKey: Key.waterMinutes, default: 45.0, defaults: defaults)
        pomodoroEnabled = Self.bool(forKey: Key.pomodoroEnabled, default: true, defaults: defaults)
        focusMinutes = Self.double(forKey: Key.focusMinutes, default: 25.0, defaults: defaults)
        shortBreakMinutes = Self.double(forKey: Key.shortBreakMinutes, default: 5.0, defaults: defaults)
        longBreakMinutes = Self.double(forKey: Key.longBreakMinutes, default: 15.0, defaults: defaults)
        longBreakEvery = Self.integer(forKey: Key.longBreakEvery, default: 4, defaults: defaults)
        eyeOverlayEnabled = Self.bool(forKey: Key.eyeOverlayEnabled, default: false, defaults: defaults)
        notificationSound = Self.bool(forKey: Key.notificationSound, default: true, defaults: defaults)
        showCountdown = Self.bool(forKey: Key.showCountdown, default: true, defaults: defaults)
        autoStartNextPhase = Self.bool(forKey: Key.autoStartNextPhase, default: false, defaults: defaults)
        let rawMode = defaults.string(forKey: Key.menuBarDisplayMode) ?? MenuBarDisplayMode.nextDue.rawValue
        menuBarDisplayMode = MenuBarDisplayMode(rawValue: rawMode) ?? .nextDue
        lastCustomEyeMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomEyeMinutes, defaults: defaults)
        lastCustomWaterMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomWaterMinutes, defaults: defaults)
        lastCustomFocusMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomFocusMinutes, defaults: defaults)
    }

    private static func bool(forKey key: String, default fallback: Bool, defaults: UserDefaults) -> Bool {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.bool(forKey: key)
    }

    private static func double(forKey key: String, default fallback: Double, defaults: UserDefaults) -> Double {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.double(forKey: key)
    }

    private static func integer(forKey key: String, default fallback: Int, defaults: UserDefaults) -> Int {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.integer(forKey: key)
    }

    var initialCustomEyeMinutes: Int {
        lastCustomEyeMinutes ?? Self.clampCustomMinutes(Int(eyeMinutes.rounded()))
    }

    var initialCustomWaterMinutes: Int {
        lastCustomWaterMinutes ?? Self.clampCustomMinutes(Int(waterMinutes.rounded()))
    }

    var initialCustomFocusMinutes: Int {
        lastCustomFocusMinutes ?? Self.clampCustomMinutes(Int(focusMinutes.rounded()))
    }

    static func clampCustomMinutes(_ minutes: Int) -> Int {
        min(max(minutes, 1), 600)
    }

    static func saveLastCustomMinutes(
        eye: Int,
        water: Int,
        focus: Int,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(clampCustomMinutes(eye), forKey: Key.lastCustomEyeMinutes)
        defaults.set(clampCustomMinutes(water), forKey: Key.lastCustomWaterMinutes)
        defaults.set(clampCustomMinutes(focus), forKey: Key.lastCustomFocusMinutes)
    }

    private static func savedCustomMinutes(forKey key: String, defaults: UserDefaults) -> Int? {
        guard let value = defaults.object(forKey: key) as? Int else { return nil }
        return clampCustomMinutes(value)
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
