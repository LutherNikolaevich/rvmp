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

    init(defaults: UserDefaults = .standard) {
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

        eyeEnabled = defaults.bool(forKey: Key.eyeEnabled)
        eyeMinutes = defaults.double(forKey: Key.eyeMinutes)
        waterEnabled = defaults.bool(forKey: Key.waterEnabled)
        waterMinutes = defaults.double(forKey: Key.waterMinutes)
        pomodoroEnabled = defaults.bool(forKey: Key.pomodoroEnabled)
        focusMinutes = defaults.double(forKey: Key.focusMinutes)
        shortBreakMinutes = defaults.double(forKey: Key.shortBreakMinutes)
        longBreakMinutes = defaults.double(forKey: Key.longBreakMinutes)
        longBreakEvery = defaults.integer(forKey: Key.longBreakEvery)
        eyeOverlayEnabled = defaults.bool(forKey: Key.eyeOverlayEnabled)
        notificationSound = defaults.bool(forKey: Key.notificationSound)
        showCountdown = defaults.bool(forKey: Key.showCountdown)
        autoStartNextPhase = defaults.bool(forKey: Key.autoStartNextPhase)
        let rawMode = defaults.string(forKey: Key.menuBarDisplayMode) ?? MenuBarDisplayMode.nextDue.rawValue
        menuBarDisplayMode = MenuBarDisplayMode(rawValue: rawMode) ?? .nextDue
        lastCustomEyeMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomEyeMinutes, defaults: defaults)
        lastCustomWaterMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomWaterMinutes, defaults: defaults)
        lastCustomFocusMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomFocusMinutes, defaults: defaults)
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
