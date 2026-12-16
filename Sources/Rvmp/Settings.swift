import Foundation
import RvmpCore

struct AppSettings: Equatable, Sendable {
    enum Key {
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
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
        static let autoClickerEnabled = "autoClickerEnabled"
        static let autoClickerMode = "autoClickerMode"
        static let autoClickerMouseButton = "autoClickerMouseButton"
        static let autoClickerClickType = "autoClickerClickType"
        static let autoClickerMouseIntervalMs = "autoClickerMouseIntervalMs"
        static let autoClickerUsesFixedPosition = "autoClickerUsesFixedPosition"
        static let autoClickerFixedX = "autoClickerFixedX"
        static let autoClickerFixedY = "autoClickerFixedY"
        static let autoClickerMouseRepeatsForever = "autoClickerMouseRepeatsForever"
        static let autoClickerMouseRepeatCount = "autoClickerMouseRepeatCount"
        static let autoClickerKeyCode = "autoClickerKeyCode"
        static let autoClickerUseCommand = "autoClickerUseCommand"
        static let autoClickerUseOption = "autoClickerUseOption"
        static let autoClickerUseControl = "autoClickerUseControl"
        static let autoClickerUseShift = "autoClickerUseShift"
        static let autoClickerKeyIntervalMs = "autoClickerKeyIntervalMs"
        static let autoClickerKeyRepeatsForever = "autoClickerKeyRepeatsForever"
        static let autoClickerKeyRepeatCount = "autoClickerKeyRepeatCount"
        static let autoClickerStartDelaySeconds = "autoClickerStartDelaySeconds"
    }

    enum Default {
        static let hasCompletedOnboarding = false
        static let eyeEnabled = true
        static let eyeMinutes = 20.0
        static let waterEnabled = true
        static let waterMinutes = 45.0
        static let pomodoroEnabled = true
        static let focusMinutes = 25.0
        static let shortBreakMinutes = 5.0
        static let longBreakMinutes = 15.0
        static let longBreakEvery = 4
        static let eyeOverlayEnabled = false
        static let notificationSound = true
        static let showCountdown = true
        static let autoStartNextPhase = false
        static let menuBarDisplayMode = MenuBarDisplayMode.nextDue.rawValue
        static let autoClickerEnabled = false
    }

    static let waterPresets: [Double] = [30, 45, 60]

    var hasCompletedOnboarding: Bool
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
    var autoClickerEnabled: Bool

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            Key.hasCompletedOnboarding: Default.hasCompletedOnboarding,
            Key.eyeEnabled: Default.eyeEnabled,
            Key.eyeMinutes: Default.eyeMinutes,
            Key.waterEnabled: Default.waterEnabled,
            Key.waterMinutes: Default.waterMinutes,
            Key.pomodoroEnabled: Default.pomodoroEnabled,
            Key.focusMinutes: Default.focusMinutes,
            Key.shortBreakMinutes: Default.shortBreakMinutes,
            Key.longBreakMinutes: Default.longBreakMinutes,
            Key.longBreakEvery: Default.longBreakEvery,
            Key.eyeOverlayEnabled: Default.eyeOverlayEnabled,
            Key.notificationSound: Default.notificationSound,
            Key.showCountdown: Default.showCountdown,
            Key.autoStartNextPhase: Default.autoStartNextPhase,
            Key.menuBarDisplayMode: Default.menuBarDisplayMode,
            Key.autoClickerEnabled: Default.autoClickerEnabled
        ])
    }

    init(defaults: UserDefaults = .standard) {
        hasCompletedOnboarding = Self.bool(forKey: Key.hasCompletedOnboarding, default: Default.hasCompletedOnboarding, defaults: defaults)
        eyeEnabled = Self.bool(forKey: Key.eyeEnabled, default: Default.eyeEnabled, defaults: defaults)
        eyeMinutes = Self.double(forKey: Key.eyeMinutes, default: Default.eyeMinutes, defaults: defaults)
        waterEnabled = Self.bool(forKey: Key.waterEnabled, default: Default.waterEnabled, defaults: defaults)
        waterMinutes = Self.double(forKey: Key.waterMinutes, default: Default.waterMinutes, defaults: defaults)
        pomodoroEnabled = Self.bool(forKey: Key.pomodoroEnabled, default: Default.pomodoroEnabled, defaults: defaults)
        focusMinutes = Self.double(forKey: Key.focusMinutes, default: Default.focusMinutes, defaults: defaults)
        shortBreakMinutes = Self.double(forKey: Key.shortBreakMinutes, default: Default.shortBreakMinutes, defaults: defaults)
        longBreakMinutes = Self.double(forKey: Key.longBreakMinutes, default: Default.longBreakMinutes, defaults: defaults)
        longBreakEvery = Self.integer(forKey: Key.longBreakEvery, default: Default.longBreakEvery, defaults: defaults)
        eyeOverlayEnabled = Self.bool(forKey: Key.eyeOverlayEnabled, default: Default.eyeOverlayEnabled, defaults: defaults)
        notificationSound = Self.bool(forKey: Key.notificationSound, default: Default.notificationSound, defaults: defaults)
        showCountdown = Self.bool(forKey: Key.showCountdown, default: Default.showCountdown, defaults: defaults)
        autoStartNextPhase = Self.bool(forKey: Key.autoStartNextPhase, default: Default.autoStartNextPhase, defaults: defaults)
        let rawMode = defaults.string(forKey: Key.menuBarDisplayMode) ?? Default.menuBarDisplayMode
        menuBarDisplayMode = MenuBarDisplayMode(rawValue: rawMode) ?? .nextDue
        lastCustomEyeMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomEyeMinutes, defaults: defaults)
        lastCustomWaterMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomWaterMinutes, defaults: defaults)
        lastCustomFocusMinutes = Self.savedCustomMinutes(forKey: Key.lastCustomFocusMinutes, defaults: defaults)
        autoClickerEnabled = Self.bool(forKey: Key.autoClickerEnabled, default: Default.autoClickerEnabled, defaults: defaults)
    }

    var anyHabitEnabled: Bool {
        eyeEnabled || waterEnabled || pomodoroEnabled
    }

    var anyFeatureEnabled: Bool {
        anyHabitEnabled || autoClickerEnabled
    }

    static func saveFeatureSelection(
        eye: Bool,
        water: Bool,
        pomodoro: Bool,
        autoClicker: Bool,
        markOnboardingComplete: Bool,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(eye, forKey: Key.eyeEnabled)
        defaults.set(water, forKey: Key.waterEnabled)
        defaults.set(pomodoro, forKey: Key.pomodoroEnabled)
        defaults.set(autoClicker, forKey: Key.autoClickerEnabled)
        if markOnboardingComplete {
            defaults.set(true, forKey: Key.hasCompletedOnboarding)
        }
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

    @discardableResult
    static func saveLastCustomMinutes(
        eye: Int,
        water: Int,
        focus: Int,
        defaults: UserDefaults = .standard
    ) -> (eye: Int, water: Int, focus: Int) {
        let clampedEye = clampCustomMinutes(eye)
        let clampedWater = clampCustomMinutes(water)
        let clampedFocus = clampCustomMinutes(focus)
        defaults.set(clampedEye, forKey: Key.lastCustomEyeMinutes)
        defaults.set(clampedWater, forKey: Key.lastCustomWaterMinutes)
        defaults.set(clampedFocus, forKey: Key.lastCustomFocusMinutes)
        return (clampedEye, clampedWater, clampedFocus)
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
