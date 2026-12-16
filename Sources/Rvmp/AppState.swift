import AppKit
import ApplicationServices
import AutoClickerCore
import CoreGraphics
import Foundation
import Observation
import RvmpCore

@MainActor
@Observable
final class AppState {
    enum ScheduleMode: Equatable {
        case stopped
        case periodic(interval: TimeInterval, tolerance: TimeInterval)
        case deadline(TimeInterval)
    }

    private(set) var engine: HabitEngine
    private(set) var settings: AppSettings
    private(set) var launchAtLoginEnabled: Bool = false
    private(set) var launchAtLoginNote: String?
    private(set) var launchAtLoginError: String?
    private(set) var menuBarSymbol: String = AppSymbol.idle
    private(set) var menuBarCountdownText: String?
    private(set) var scheduleMode: ScheduleMode = .stopped
    private(set) var isPopoverOpen: Bool = false

    let notifications = NotificationManager()
    let eyeOverlay = EyeBreakOverlayController()
    let autoClicker: AutoClickerController
    let onboarding = OnboardingWindowController()

    private let defaults: UserDefaults
    private let defaultsCenter: NotificationCenter
    private let distributedCenter: NotificationCenter
    private let configureNotifications: Bool
    private let now: () -> Date
    private let loginItem = LaunchAtLogin()
    private var ticker: Timer?
    private var activityToken: NSObjectProtocol?
    private var scheduledMaxStep: TimeInterval = 5
    private var scheduledDeadlineDate: Date?
    private(set) var scheduledTimerGeneration: Int = 0
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var defaultsObserver: NSObjectProtocol?
    private var didCheckLaunchOnboarding = false

    init(
        defaults: UserDefaults = .standard,
        defaultsCenter: NotificationCenter = .default,
        distributedCenter: NotificationCenter = DistributedNotificationCenter.default(),
        observeWorkspace: Bool = true,
        configureNotifications: Bool = true,
        configureHotkeys: Bool = true,
        autoClickerPoster: EventPosting = CGEventPoster(),
        accessibilityTrustCheck: @escaping () -> Bool = { AXIsProcessTrusted() },
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.defaultsCenter = defaultsCenter
        self.distributedCenter = distributedCenter
        self.configureNotifications = configureNotifications
        self.now = now

        AppSettings.registerDefaults(in: defaults)
        let settings = AppSettings(defaults: defaults)
        self.settings = settings
        self.engine = HabitEngine(config: settings.engineConfig, now: now(), autostart: false)
        self.autoClicker = AutoClickerController(
            defaults: defaults,
            poster: autoClickerPoster,
            trustCheck: accessibilityTrustCheck,
            enableHotkeys: configureHotkeys
        )
        self.autoClicker.onStateChange = { [weak self] in
            self?.refreshMenuBarPresentation()
        }

        refreshLaunchAtLogin()
        mutate { applyEnabledState(to: &$0, from: settings) }
        autoClicker.setEnabled(settings.autoClickerEnabled)
        if Self.screenIsLocked() {
            mutate { $0.pauseForSystem(now: now()) }
        }
        refreshMenuBarPresentation()
        updateScheduling()
        observeSystem(observeWorkspace: observeWorkspace)
        if configureNotifications {
            notifications.configure()
            if settings.hasCompletedOnboarding && settings.anyHabitEnabled {
                notifications.requestAuthorizationIfNeeded()
            }
        }
    }

    var isActivityActive: Bool {
        activityToken != nil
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

    var enabledHabits: [Habit] {
        Habit.allCases.filter { engine.state(for: $0).enabled }
    }

    var anyFeatureEnabled: Bool {
        settings.anyFeatureEnabled
    }

    var needsOnboarding: Bool {
        !settings.hasCompletedOnboarding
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

    func presentOnboardingIfNeeded() {
        guard !didCheckLaunchOnboarding else { return }
        didCheckLaunchOnboarding = true
        if !settings.hasCompletedOnboarding {
            showOnboarding()
        }
    }

    func showOnboarding() {
        onboarding.show(state: self)
    }

    func completeOnboarding(eye: Bool, water: Bool, pomodoro: Bool, autoClicker: Bool) {
        AppSettings.saveFeatureSelection(
            eye: eye,
            water: water,
            pomodoro: pomodoro,
            autoClicker: autoClicker,
            markOnboardingComplete: true,
            defaults: defaults
        )
        reloadSettings()
        if configureNotifications && settings.anyHabitEnabled {
            notifications.requestAuthorizationIfNeeded()
        }
        onboarding.close()
    }

    func setPopoverOpen(_ open: Bool) {
        guard isPopoverOpen != open else { return }
        if open, case .deadline = scheduleMode {
            advanceEngineToNow()
        }
        isPopoverOpen = open
        refreshMenuBarPresentation()
        updateScheduling()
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
        let saved = AppSettings.saveLastCustomMinutes(
            eye: eye,
            water: water,
            focus: focus,
            defaults: defaults
        )
        reloadSettings()
        startAll(customMinutes: [
            .eye: Double(saved.eye),
            .water: Double(saved.water),
            .pomodoro: Double(saved.focus)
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
        if case .deadline = scheduleMode, engine.hasRunningTimers && !engine.isSystemPaused {
            advanceEngineToNow()
        }
        var copy = self.engine
        guard let event = copy.fire(.eye) else { return }
        self.engine = copy
        refreshMenuBarPresentation()
        updateScheduling()
        handle(event, forceOverlay: true)
    }

    func reloadSettings() {
        let updated = AppSettings(defaults: defaults)
        guard updated != settings else { return }
        settings = updated
        autoClicker.setEnabled(updated.autoClickerEnabled)
        mutate {
            $0.apply(updated.engineConfig)
            applyEnabledState(to: &$0, from: updated)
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

    func tick() {
        guard engine.hasRunningTimers && !engine.isSystemPaused else { return }
        advanceEngineToNow()
        if case .deadline = scheduleMode,
           engine.hasRunningTimers && !engine.isSystemPaused,
           ticker?.isValid != true {
            updateScheduling()
        }
    }

    func invalidate() {
        stopScheduling()

        let wsCenter = NSWorkspace.shared.notificationCenter
        for token in workspaceObservers {
            wsCenter.removeObserver(token)
        }
        workspaceObservers = []

        for token in distributedObservers {
            distributedCenter.removeObserver(token)
        }
        distributedObservers = []

        if let defaultsObserver {
            defaultsCenter.removeObserver(defaultsObserver)
            self.defaultsObserver = nil
        }

        autoClicker.invalidate()
        onboarding.close()
    }

    private func applyEnabledState(to engine: inout HabitEngine, from settings: AppSettings) {
        engine.setEnabled(settings.eyeEnabled, for: .eye)
        engine.setEnabled(settings.waterEnabled, for: .water)
        engine.setEnabled(settings.pomodoroEnabled, for: .pomodoro)
    }

    private func stopScheduling() {
        ticker?.invalidate()
        ticker = nil
        scheduledDeadlineDate = nil
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
        scheduleMode = .stopped
        scheduledMaxStep = 5
    }

    private func updateScheduling() {
        guard engine.hasRunningTimers && !engine.isSystemPaused else {
            stopScheduling()
            return
        }

        if activityToken == nil {
            activityToken = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "Habit timer active"
            )
        }

        if isPopoverOpen || settings.showCountdown {
            let desired: ScheduleMode = .periodic(interval: 1, tolerance: 0.25)
            scheduledMaxStep = 5
            scheduledDeadlineDate = nil
            if scheduleMode != desired || ticker == nil {
                ticker?.invalidate()
                let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                    Self.onMain {
                        self?.tick()
                    }
                }
                timer.tolerance = 0.25
                RunLoop.main.add(timer, forMode: .common)
                ticker = timer
                scheduleMode = desired
                scheduledTimerGeneration += 1
            }
        } else {
            let delay = max(0.05, engine.nextEventInterval ?? 1)
            let targetDate = now().addingTimeInterval(delay)
            let tolerance = min(2.0, max(0.05, delay * 0.02))
            scheduledMaxStep = delay + max(5, tolerance + 2)
            if case .deadline = scheduleMode,
               ticker?.isValid == true,
               let existing = scheduledDeadlineDate,
               abs(existing.timeIntervalSince(targetDate)) < 0.05 {
                scheduleMode = .deadline(delay)
                return
            }
            ticker?.invalidate()
            let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
                Self.onMain {
                    self?.tick()
                }
            }
            timer.tolerance = tolerance
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
            scheduledDeadlineDate = targetDate
            scheduleMode = .deadline(delay)
            scheduledTimerGeneration += 1
        }
    }

    private func observeSystem(observeWorkspace: Bool) {
        if observeWorkspace {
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
                    queue: nil
                ) { [weak self] _ in
                    Self.onMain {
                        self?.handleSystemPause()
                    }
                }
                workspaceObservers.append(token)
            }

            for name in resumeNames {
                let token = center.addObserver(
                    forName: name,
                    object: nil,
                    queue: nil
                ) { [weak self] _ in
                    Self.onMain {
                        self?.resumeAfterSystemIfUnlocked()
                    }
                }
                workspaceObservers.append(token)
            }
        }

        let lockToken = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Self.onMain {
                self?.handleSystemPause()
            }
        }
        distributedObservers.append(lockToken)

        let unlockToken = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Self.onMain {
                self?.handleSystemResume()
            }
        }
        distributedObservers.append(unlockToken)

        defaultsObserver = defaultsCenter.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: nil
        ) { [weak self] _ in
            Self.onMain {
                self?.reloadSettings()
            }
        }
    }

    private func handleSystemPause() {
        autoClicker.stop()
        mutate { $0.pauseForSystem(now: now()) }
    }

    private func handleSystemResume() {
        mutate { $0.resumeAfterSystem(now: now()) }
    }

    private func resumeAfterSystemIfUnlocked() {
        guard !Self.screenIsLocked() else { return }
        handleSystemResume()
    }

    private func advanceEngineToNow() {
        let current = now()
        var copy = engine
        let events = copy.tick(now: current, maxStep: scheduledMaxStep)
        let changed = copy.eye != engine.eye
            || copy.water != engine.water
            || copy.pomodoro != engine.pomodoro
            || copy.pomodoroPhase != engine.pomodoroPhase
            || copy.completedFocusSessions != engine.completedFocusSessions
            || !events.isEmpty
        guard changed else { return }

        engine = copy
        refreshMenuBarPresentation()
        updateScheduling()

        for event in events {
            handle(event)
        }
    }

    private func refreshMenuBarPresentation() {
        let newSymbol: String
        let newCountdown: String?
        if let habit = menuBarHabit {
            newSymbol = symbol(for: habit)
            newCountdown = settings.showCountdown
                ? CountdownFormatter.string(from: timerState(habit).remaining)
                : nil
        } else if settings.autoClickerEnabled && autoClicker.isRunning {
            newSymbol = AppSymbol.autoClicker
            newCountdown = settings.showCountdown ? "\(autoClicker.actionCount)" : nil
        } else if settings.autoClickerEnabled && !anyEnabled {
            newSymbol = AppSymbol.autoClicker
            newCountdown = nil
        } else {
            newSymbol = AppSymbol.idle
            newCountdown = nil
        }

        if menuBarSymbol != newSymbol {
            menuBarSymbol = newSymbol
        }
        if menuBarCountdownText != newCountdown {
            menuBarCountdownText = newCountdown
        }
    }

    private func handle(_ event: HabitEvent, forceOverlay: Bool = false) {
        let sound = settings.notificationSound
        switch event {
        case .eyeDue:
            sendNotification(
                title: "Eye break",
                body: "Look 20 feet away for 20 seconds.",
                sound: sound
            )
            if forceOverlay || settings.eyeOverlayEnabled {
                eyeOverlay.show(duration: 20)
            }

        case .waterDue:
            sendNotification(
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
                    sendNotification(
                        title: "Long break",
                        body: settings.autoStartNextPhase
                            ? "\(sessionPhrase) Rest for \(longMinutes) \(longMinuteWord)."
                            : "\(sessionPhrase) Press play for a \(longMinutes) minute break.",
                        sound: sound
                    )
                } else {
                    sendNotification(
                        title: "Focus complete",
                        body: settings.autoStartNextPhase
                            ? "Take a \(Int(settings.shortBreakMinutes)) minute break."
                            : "Press play for a \(Int(settings.shortBreakMinutes)) minute break.",
                        sound: sound
                    )
                }
            } else {
                sendNotification(
                    title: "Break over",
                    body: settings.autoStartNextPhase
                        ? "Focus starts now."
                        : "Press play to start your next focus session.",
                    sound: sound
                )
            }
        }
    }

    private func sendNotification(title: String, body: String, sound: Bool) {
        guard configureNotifications else { return }
        notifications.notify(title: title, body: body, sound: sound)
    }

    private func mutate(_ change: (inout HabitEngine) -> Void) {
        if case .deadline = scheduleMode, engine.hasRunningTimers && !engine.isSystemPaused {
            advanceEngineToNow()
        }
        var copy = engine
        if !copy.hasRunningTimers {
            copy.syncClock(to: now())
        }
        change(&copy)
        engine = copy
        refreshMenuBarPresentation()
        updateScheduling()
    }

    private func minutesText(_ minutes: Double) -> String {
        "\(Int(minutes.rounded())) min"
    }

    private nonisolated static func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(work)
        } else {
            DispatchQueue.main.async {
                work()
            }
        }
    }

    private static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
