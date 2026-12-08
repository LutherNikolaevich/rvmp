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
    private var pauseState = SystemPauseState()

    init() {
        AppSettings.registerDefaults()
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

    var anyRunning: Bool {
        engine.hasRunningTimers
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
        switch habit {
        case .eye:
            return "eye"
        case .water:
            return "drop.fill"
        case .pomodoro:
            switch engine.pomodoroPhase {
            case .focus:
                return "timer"
            case .shortBreak, .longBreak:
                return "cup.and.saucer.fill"
            }
        }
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

    func pauseAll() {
        mutate { $0.pauseAll() }
    }

    func snoozeAll() {
        mutate { $0.snoozeAll() }
    }

    func resetAll() {
        mutate { $0.resetAll() }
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
                    self?.markSuspended(name, true)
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
                    self?.markSuspended(name, false)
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

    private func markSuspended(_ name: Notification.Name, _ suspended: Bool) {
        switch name {
        case NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification:
            pauseState.displayAsleep = suspended
        case NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification:
            pauseState.systemAsleep = suspended
        default:
            break
        }
    }

    private func resumeAfterSystemIfUnlocked() {
        pauseState.isLocked = Self.screenIsLocked()
        guard !pauseState.shouldPause else { return }
        mutate { $0.resumeAfterSystem(now: Date()) }
    }

    private func tick() {
        guard engine.hasRunningTimers || engine.isSystemPaused else { return }

        let now = Date()
        pauseState.isLocked = Self.screenIsLocked()
        if pauseState.shouldPause {
            if !engine.isSystemPaused {
                mutate { $0.pauseForSystem(now: now) }
            }
        } else if engine.isSystemPaused {
            mutate { $0.resumeAfterSystem(now: now) }
        }

        guard engine.hasRunningTimers else { return }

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
                    notifications.notify(
                        title: "Long break",
                        body: settings.autoStartNextPhase
                            ? "Four focus sessions done. Rest for \(Int(settings.longBreakMinutes)) minutes."
                            : "Four focus sessions done. Press play for a \(Int(settings.longBreakMinutes)) minute break.",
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
        copy.alignClock(now: Date())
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
