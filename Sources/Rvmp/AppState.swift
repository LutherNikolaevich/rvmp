import AppKit
import CoreGraphics
import Foundation
import Observation
import RvmpCore

@MainActor
@Observable
final class AppState {
    private(set) var engine: HabitEngine
    private(set) var settings: AppSettings
    private(set) var launchAtLoginEnabled: Bool = false
    private(set) var launchAtLoginNote: String?
    private(set) var launchAtLoginError: String?

    let notifications = NotificationManager()
    let eyeOverlay = EyeBreakOverlayController()

    private let loginItem = LaunchAtLogin()
    private var ticker: Timer?
    private var activityToken: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var defaultsObserver: NSObjectProtocol?

    init() {
        let settings = AppSettings()
        self.settings = settings
        self.engine = HabitEngine(config: settings.engineConfig, autostart: false)
        refreshLaunchAtLogin()
        applyEnabledState()
        notifications.configure()
        startTicker()
        observeSystem()
        notifications.requestAuthorizationIfNeeded()
    }

    var nextDueHabit: Habit? {
        engine.hasRunningTimers ? engine.nextDue : nil
    }

    var menuBarHabit: Habit? {
        engine.menuBarHabit(for: settings.menuBarDisplayMode)
    }

    var anyRunning: Bool {
        engine.hasRunningTimers
    }

    var hasPartiallyElapsedTimers: Bool {
        engine.hasPartiallyElapsedTimers
    }

    var anyEnabled: Bool {
        engine.hasEnabledTimers
    }

    func timerState(_ habit: Habit) -> TimerState {
        engine.state(for: habit)
    }

    func title(for habit: Habit) -> String {
        switch habit {
        case .eye:
            return "Eye break"
        case .water:
            return "Water"
        case .pomodoro:
            return "Pomodoro"
        }
    }

    func symbol(for habit: Habit) -> String {
        AppSymbol.habit(habit, pomodoroPhase: engine.pomodoroPhase)
    }

    func subtitle(for habit: Habit) -> String {
        let timer = engine.state(for: habit)
        guard timer.enabled else { return "Disabled" }

        var text: String
        switch habit {
        case .eye:
            text = "Every \(minutesText(timer.interval / 60)) · 20 s break"
        case .water:
            text = "Every \(minutesText(timer.interval / 60))"
        case .pomodoro:
            let every = max(1, settings.longBreakEvery)
            switch engine.pomodoroPhase {
            case .focus:
                let session = engine.completedFocusSessions % every + 1
                text = "Focus \(minutesText(timer.interval / 60)) · session \(session) of \(every)"
            case .shortBreak:
                text = "Short break \(minutesText(timer.interval / 60))"
            case .longBreak:
                text = "Long break \(minutesText(timer.interval / 60))"
            }
        }

        return timer.isRunning ? text : "Paused · \(text)"
    }

    func toggle(_ habit: Habit) {
        mutate { $0.toggle(habit) }
    }

    func skip(_ habit: Habit) {
        mutate { $0.skip(habit) }
    }

    func startAll(customMinutes: [Habit: TimeInterval] = [:]) {
        mutate { $0.startAll(customMinutes: customMinutes) }
    }

    func startAllWithCustomMinutes(eye: Int, water: Int, focus: Int) {
        let clampedEye = AppSettings.clampCustomMinutes(eye)
        let clampedWater = AppSettings.clampCustomMinutes(water)
        let clampedFocus = AppSettings.clampCustomMinutes(focus)
        AppSettings.saveLastCustomMinutes(eye: clampedEye, water: clampedWater, focus: clampedFocus)
        reloadSettings()
        startAll(customMinutes: [
            .eye: Double(clampedEye),
            .water: Double(clampedWater),
            .pomodoro: Double(clampedFocus)
        ])
    }

    func pauseAll() {
        mutate { $0.pauseAll() }
    }

    func resumeAll() {
        mutate { $0.resumeAll() }
    }

    func resetAll() {
        mutate { $0.resetAll() }
    }

    func snoozeAll() {
        mutate { $0.snoozeAll() }
    }

    func breakNow() {
        var engine = self.engine
        guard let event = engine.fire(.eye) else { return }
        self.engine = engine
        handle(event, forceOverlay: true)
    }

    func reloadSettings() {
        let updated = AppSettings()
        guard updated != settings else { return }
        settings = updated
        mutate {
            $0.apply(updated.engineConfig)
            $0.setEnabled(updated.eyeEnabled, for: .eye)
            $0.setEnabled(updated.waterEnabled, for: .water)
            $0.setEnabled(updated.pomodoroEnabled, for: .pomodoro)
        }
    }

    func refreshLaunchAtLogin() {
        launchAtLoginEnabled = loginItem.isEnabled
        launchAtLoginNote = loginItem.statusNote
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItem.set(enabled)
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
        refreshLaunchAtLogin()
    }

    private func applyEnabledState() {
        mutate {
            $0.setEnabled(settings.eyeEnabled, for: .eye)
            $0.setEnabled(settings.waterEnabled, for: .water)
            $0.setEnabled(settings.pomodoroEnabled, for: .pomodoro)
        }
    }

    private func startTicker() {
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Habit timer tick"
        )
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func observeSystem() {
        let center = NSWorkspace.shared.notificationCenter
        let pauseNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        let resumeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]

        for name in pauseNames {
            let token = center.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.mutate { $0.pauseForSystem(now: Date()) }
                }
            }
            workspaceObservers.append(token)
        }

        for name in resumeNames {
            let token = center.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.resumeAfterSystemIfUnlocked()
                }
            }
            workspaceObservers.append(token)
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.reloadSettings()
            }
        }
    }

    private func resumeAfterSystemIfUnlocked() {
        guard !Self.screenIsLocked() else { return }
        mutate { $0.resumeAfterSystem(now: Date()) }
    }

    private func tick() {
        let now = Date()
        if Self.screenIsLocked() {
            if !engine.isSystemPaused {
                mutate { $0.pauseForSystem(now: now) }
            }
        } else if engine.isSystemPaused {
            mutate { $0.resumeAfterSystem(now: now) }
        }

        var engine = self.engine
        let events = engine.tick(now: now)
        self.engine = engine

        for event in events {
            handle(event)
        }
    }

    private func handle(_ event: HabitEvent, forceOverlay: Bool = false) {
        let sound = settings.notificationSound
        switch event {
        case .eyeDue:
            notifications.notify(
                title: "Eye break",
                body: "Look 20 feet away for 20 seconds.",
                sound: sound
            )
            if forceOverlay || settings.eyeOverlayEnabled {
                eyeOverlay.show(duration: 20)
            }

        case .waterDue:
            notifications.notify(
                title: "Sip some water",
                body: "Take a moment and drink some water.",
                sound: sound
            )

        case .pomodoroPhaseEnded(let phase):
            if phase == .focus {
                if engine.pomodoroPhase == .longBreak {
                    let count = max(1, settings.longBreakEvery)
                    let sessionPhrase = count == 1
                        ? "1 focus session done."
                        : "\(count) focus sessions done."
                    let longMinutes = Int(settings.longBreakMinutes)
                    let longMinuteWord = longMinutes == 1 ? "minute" : "minutes"
                    notifications.notify(
                        title: "Long break",
                        body: settings.autoStartNextPhase
                            ? "\(sessionPhrase) Rest for \(longMinutes) \(longMinuteWord)."
                            : "\(sessionPhrase) Press play for a \(longMinutes) minute break.",
                        sound: sound
                    )
                } else {
                    notifications.notify(
                        title: "Focus complete",
                        body: settings.autoStartNextPhase
                            ? "Take a \(Int(settings.shortBreakMinutes)) minute break."
                            : "Press play for a \(Int(settings.shortBreakMinutes)) minute break.",
                        sound: sound
                    )
                }
            } else {
                notifications.notify(
                    title: "Break over",
                    body: settings.autoStartNextPhase
                        ? "Focus starts now."
                        : "Press play to start your next focus session.",
                    sound: sound
                )
            }
        }
    }

    private func mutate(_ change: (inout HabitEngine) -> Void) {
        var copy = engine
        change(&copy)
        engine = copy
    }

    private func minutesText(_ minutes: Double) -> String {
        "\(Int(minutes.rounded())) min"
    }

    private static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
