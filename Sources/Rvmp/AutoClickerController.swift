import AppKit
import AutoClickerCore
import CoreGraphics
import Foundation
import Observation

@MainActor
@Observable
final class AutoClickerController {
    enum Mode: String, CaseIterable, Identifiable {
        case mouse = "Mouse"
        case keyboard = "Keyboard"

        var id: String { rawValue }
    }

    var mode: Mode {
        didSet {
            persist(mode.rawValue, old: oldValue.rawValue, forKey: AppSettings.Key.autoClickerMode)
        }
    }

    var button: MouseButton {
        didSet {
            persist(button.rawValue, old: oldValue.rawValue, forKey: AppSettings.Key.autoClickerMouseButton)
        }
    }

    var clickType: ClickType {
        didSet {
            persist(clickType.rawValue, old: oldValue.rawValue, forKey: AppSettings.Key.autoClickerClickType)
        }
    }

    var mouseIntervalMs: Int {
        didSet {
            let clamped = AutomationEngine.clampedInterval(mouseIntervalMs)
            if mouseIntervalMs != clamped {
                mouseIntervalMs = clamped
                return
            }
            persist(mouseIntervalMs, old: oldValue, forKey: AppSettings.Key.autoClickerMouseIntervalMs)
        }
    }

    var usesFixedPosition: Bool {
        didSet {
            persist(usesFixedPosition, old: oldValue, forKey: AppSettings.Key.autoClickerUsesFixedPosition)
        }
    }

    var fixedPoint: CGPoint? {
        didSet {
            guard fixedPoint != oldValue else { return }
            if let fixedPoint {
                defaults.set(Double(fixedPoint.x), forKey: AppSettings.Key.autoClickerFixedX)
                defaults.set(Double(fixedPoint.y), forKey: AppSettings.Key.autoClickerFixedY)
            } else {
                defaults.removeObject(forKey: AppSettings.Key.autoClickerFixedX)
                defaults.removeObject(forKey: AppSettings.Key.autoClickerFixedY)
            }
        }
    }

    var mouseRepeatsForever: Bool {
        didSet {
            persist(mouseRepeatsForever, old: oldValue, forKey: AppSettings.Key.autoClickerMouseRepeatsForever)
        }
    }

    var mouseRepeatCount: Int {
        didSet {
            let clamped = max(1, mouseRepeatCount)
            if mouseRepeatCount != clamped {
                mouseRepeatCount = clamped
                return
            }
            persist(mouseRepeatCount, old: oldValue, forKey: AppSettings.Key.autoClickerMouseRepeatCount)
        }
    }

    var keyCode: CGKeyCode? {
        didSet {
            guard keyCode != oldValue else { return }
            if let keyCode {
                defaults.set(Int(keyCode), forKey: AppSettings.Key.autoClickerKeyCode)
            } else {
                defaults.removeObject(forKey: AppSettings.Key.autoClickerKeyCode)
            }
        }
    }

    var useCommand: Bool {
        didSet {
            persist(useCommand, old: oldValue, forKey: AppSettings.Key.autoClickerUseCommand)
        }
    }

    var useOption: Bool {
        didSet {
            persist(useOption, old: oldValue, forKey: AppSettings.Key.autoClickerUseOption)
        }
    }

    var useControl: Bool {
        didSet {
            persist(useControl, old: oldValue, forKey: AppSettings.Key.autoClickerUseControl)
        }
    }

    var useShift: Bool {
        didSet {
            persist(useShift, old: oldValue, forKey: AppSettings.Key.autoClickerUseShift)
        }
    }

    var keyIntervalMs: Int {
        didSet {
            let clamped = AutomationEngine.clampedInterval(keyIntervalMs)
            if keyIntervalMs != clamped {
                keyIntervalMs = clamped
                return
            }
            persist(keyIntervalMs, old: oldValue, forKey: AppSettings.Key.autoClickerKeyIntervalMs)
        }
    }

    var keyRepeatsForever: Bool {
        didSet {
            persist(keyRepeatsForever, old: oldValue, forKey: AppSettings.Key.autoClickerKeyRepeatsForever)
        }
    }

    var keyRepeatCount: Int {
        didSet {
            let clamped = max(1, keyRepeatCount)
            if keyRepeatCount != clamped {
                keyRepeatCount = clamped
                return
            }
            persist(keyRepeatCount, old: oldValue, forKey: AppSettings.Key.autoClickerKeyRepeatCount)
        }
    }

    var startDelaySeconds: Int {
        didSet {
            let clamped = min(max(startDelaySeconds, 0), 60)
            if startDelaySeconds != clamped {
                startDelaySeconds = clamped
                return
            }
            persist(startDelaySeconds, old: oldValue, forKey: AppSettings.Key.autoClickerStartDelaySeconds)
        }
    }

    private(set) var isEnabled = false
    private(set) var isRecordingKey = false
    private(set) var pickCountdown: Int?
    private(set) var recordingHint: String?

    var isRunning: Bool { engine.isRunning }
    var actionCount: Int { engine.actionCount }

    let engine: AutomationEngine
    let permissions: AccessibilityPermissions
    var onStateChange: (() -> Void)?

    private let defaults: UserDefaults
    private let hotkeys = HotkeyManager()
    private let enableHotkeys: Bool
    private var pickTask: Task<Void, Never>?
    private var keyMonitor: Any?

    init(
        defaults: UserDefaults = .standard,
        poster: EventPosting = CGEventPoster(),
        trustCheck: @escaping () -> Bool = { AXIsProcessTrusted() },
        enableHotkeys: Bool = true
    ) {
        self.defaults = defaults
        self.enableHotkeys = enableHotkeys
        self.engine = AutomationEngine(poster: poster)
        self.permissions = AccessibilityPermissions(trustCheck: trustCheck)

        self.mode = Self.readEnum(forKey: AppSettings.Key.autoClickerMode, default: .mouse, defaults: defaults)
        self.button = Self.readEnum(forKey: AppSettings.Key.autoClickerMouseButton, default: .left, defaults: defaults)
        self.clickType = Self.readEnum(forKey: AppSettings.Key.autoClickerClickType, default: .single, defaults: defaults)
        self.mouseIntervalMs = AutomationEngine.clampedInterval(
            Self.readValue(forKey: AppSettings.Key.autoClickerMouseIntervalMs, default: 100, defaults: defaults)
        )
        self.usesFixedPosition = Self.readValue(forKey: AppSettings.Key.autoClickerUsesFixedPosition, default: false, defaults: defaults)
        if let x = defaults.object(forKey: AppSettings.Key.autoClickerFixedX) as? Double,
           let y = defaults.object(forKey: AppSettings.Key.autoClickerFixedY) as? Double {
            self.fixedPoint = CGPoint(x: x, y: y)
        } else {
            self.fixedPoint = nil
        }

        self.mouseRepeatsForever = Self.readValue(forKey: AppSettings.Key.autoClickerMouseRepeatsForever, default: true, defaults: defaults)
        self.mouseRepeatCount = max(1, Self.readValue(forKey: AppSettings.Key.autoClickerMouseRepeatCount, default: 10, defaults: defaults))
        self.keyCode = (defaults.object(forKey: AppSettings.Key.autoClickerKeyCode) as? Int).map { CGKeyCode($0) }
        self.useCommand = Self.readValue(forKey: AppSettings.Key.autoClickerUseCommand, default: false, defaults: defaults)
        self.useOption = Self.readValue(forKey: AppSettings.Key.autoClickerUseOption, default: false, defaults: defaults)
        self.useControl = Self.readValue(forKey: AppSettings.Key.autoClickerUseControl, default: false, defaults: defaults)
        self.useShift = Self.readValue(forKey: AppSettings.Key.autoClickerUseShift, default: false, defaults: defaults)
        self.keyIntervalMs = AutomationEngine.clampedInterval(
            Self.readValue(forKey: AppSettings.Key.autoClickerKeyIntervalMs, default: 100, defaults: defaults)
        )
        self.keyRepeatsForever = Self.readValue(forKey: AppSettings.Key.autoClickerKeyRepeatsForever, default: true, defaults: defaults)
        self.keyRepeatCount = max(1, Self.readValue(forKey: AppSettings.Key.autoClickerKeyRepeatCount, default: 10, defaults: defaults))
        self.startDelaySeconds = min(
            max(Self.readValue(forKey: AppSettings.Key.autoClickerStartDelaySeconds, default: 2, defaults: defaults), 0),
            60
        )

        self.engine.onStateChange = { [weak self] in
            guard let self else { return }
            if self.enableHotkeys {
                self.hotkeys.setCornerFailsafeArmed(self.engine.isRunning)
            }
            self.onStateChange?()
        }
    }

    var isHotkeysInstalled: Bool {
        hotkeys.isInstalled
    }

    var isAccessibilityTrusted: Bool {
        permissions.isTrusted
    }

    var canStart: Bool {
        switch mode {
        case .mouse:
            return !usesFixedPosition || fixedPoint != nil
        case .keyboard:
            return keyCode != nil
        }
    }

    var keyDisplayName: String {
        guard let keyCode else { return "Not set" }
        var prefix = ""
        if useCommand { prefix += "⌘" }
        if useOption { prefix += "⌥" }
        if useControl { prefix += "⌃" }
        if useShift { prefix += "⇧" }
        return prefix + KeyCodeMap.name(for: keyCode)
    }

    var summary: String {
        switch mode {
        case .mouse:
            let buttonLabel = button.rawValue.capitalized
            let clickLabel = clickType == .double ? "double" : "single"
            if usesFixedPosition {
                if let fixedPoint {
                    return "\(buttonLabel) \(clickLabel) · \(mouseIntervalMs) ms · Fixed (\(Int(fixedPoint.x)), \(Int(fixedPoint.y)))"
                }
                return "\(buttonLabel) \(clickLabel) · \(mouseIntervalMs) ms · Pick fixed point"
            }
            return "\(buttonLabel) \(clickLabel) · \(mouseIntervalMs) ms · Cursor"
        case .keyboard:
            guard keyCode != nil else { return "Keyboard · No key set" }
            return "\(keyDisplayName) · \(keyIntervalMs) ms"
        }
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            guard !isEnabled else { return }
            isEnabled = true
            permissions.refresh()
            if enableHotkeys {
                hotkeys.install(
                    onToggle: { [weak self] in self?.toggle() },
                    onStop: { [weak self] in self?.stop() }
                )
            }
        } else {
            stop()
            pickTask?.cancel()
            pickTask = nil
            pickCountdown = nil
            cancelRecordingKey()
            hotkeys.uninstall()
            isEnabled = false
        }
    }

    func start() {
        guard isEnabled, !isRunning else { return }
        permissions.refresh()
        guard permissions.isTrusted, let action = makeAction() else { return }
        engine.start(action, startDelay: TimeInterval(startDelaySeconds))
    }

    func stop() {
        engine.stop()
    }

    func toggle() {
        guard isEnabled, !isRecordingKey else { return }
        if isRunning {
            stop()
        } else {
            start()
        }
    }

    func pickLocation() {
        guard !isRunning else { return }
        pickTask?.cancel()
        pickTask = Task { @MainActor [weak self] in
            for remaining in stride(from: 3, to: 0, by: -1) {
                guard let self, !Task.isCancelled else { return }
                self.pickCountdown = remaining
                try? await Task.sleep(for: .seconds(1))
            }
            guard let self, !Task.isCancelled else { return }
            self.pickCountdown = nil
            self.fixedPoint = CGEvent(source: nil)?.location
        }
    }

    func startRecordingKey() {
        guard !isRunning else { return }
        cancelRecordingKey()
        isRecordingKey = true
        recordingHint = nil
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.captureKey(CGKeyCode(event.keyCode))
            }
            return nil
        }
    }

    func captureKey(_ pressed: CGKeyCode) {
        if pressed == HotkeyManager.toggleKeyCode {
            recordingHint = "F6 is reserved for Start/Stop"
            return
        }
        if pressed != HotkeyManager.escapeKeyCode {
            keyCode = pressed
        }
        cancelRecordingKey()
    }

    func cancelRecordingKey() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        isRecordingKey = false
        recordingHint = nil
    }

    func invalidate() {
        setEnabled(false)
        engine.onStateChange = nil
    }

    private func persist<T: Equatable>(_ value: T, old oldValue: T, forKey key: String) {
        guard value != oldValue else { return }
        defaults.set(value, forKey: key)
    }

    private static func readEnum<T: RawRepresentable>(
        forKey key: String,
        default fallback: T,
        defaults: UserDefaults
    ) -> T where T.RawValue == String {
        let raw = defaults.string(forKey: key) ?? fallback.rawValue
        return T(rawValue: raw) ?? fallback
    }

    private static func readValue<T>(
        forKey key: String,
        default fallback: T,
        defaults: UserDefaults
    ) -> T {
        defaults.object(forKey: key) as? T ?? fallback
    }

    private func makeAction() -> AutomationEngine.Action? {
        switch mode {
        case .mouse:
            let position: ClickPosition
            if usesFixedPosition {
                guard let fixedPoint else { return nil }
                position = .fixed(fixedPoint)
            } else {
                position = .current
            }
            return .mouse(ClickConfig(
                button: button,
                clickType: clickType,
                intervalMs: mouseIntervalMs,
                position: position,
                repeatMode: mouseRepeatsForever ? .untilStopped : .times(mouseRepeatCount)
            ))
        case .keyboard:
            guard let keyCode else { return nil }
            return .key(KeyConfig(
                keyCode: keyCode,
                modifiers: modifierFlags,
                intervalMs: keyIntervalMs,
                repeatMode: keyRepeatsForever ? .untilStopped : .times(keyRepeatCount)
            ))
        }
    }

    private var modifierFlags: CGEventFlags {
        var flags = CGEventFlags()
        if useCommand { flags.insert(.maskCommand) }
        if useOption { flags.insert(.maskAlternate) }
        if useControl { flags.insert(.maskControl) }
        if useShift { flags.insert(.maskShift) }
        return flags
    }
}
