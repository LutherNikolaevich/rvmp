import AppKit
import CoreGraphics
import Foundation
import Observation
import RvmpCore

@MainActor
@Observable
final class MenuBarDisplay {
    var symbol: String = "hourglass"
    var countdown: String?
}

@MainActor
@Observable
final class PopoverDisplay {
    var eye: TimerState
    var water: TimerState
    var pomodoro: TimerState
    var pomodoroPhase: PomodoroPhase
    var completedFocusSessions: Int
    var longBreakEvery: Int
    var anyRunning: Bool
    var anyEnabled: Bool

    init(engine: HabitEngine, longBreakEvery: Int) {
        self.eye = engine.eye
        self.water = engine.water
        self.pomodoro = engine.pomodoro
        self.pomodoroPhase = engine.pomodoroPhase
        self.completedFocusSessions = engine.completedFocusSessions
        self.longBreakEvery = longBreakEvery
        self.anyRunning = engine.hasRunningTimers
        self.anyEnabled = engine.hasEnabledTimers
    }

    func timerState(_ habit: Habit) -> TimerState {
        switch habit {
        case .eye:
            return eye
        case .water:
            return water
        case .pomodoro:
            return pomodoro
        }
    }

    func update(from engine: HabitEngine, longBreakEvery: Int) {
        if eye != engine.eye { eye = engine.eye }
        if water != engine.water { water = engine.water }
        if pomodoro != engine.pomodoro { pomodoro = engine.pomodoro }
        if pomodoroPhase != engine.pomodoroPhase { pomodoroPhase = engine.pomodoroPhase }
        if completedFocusSessions != engine.completedFocusSessions {
            completedFocusSessions = engine.completedFocusSessions
        }
        if self.longBreakEvery != longBreakEvery { self.longBreakEvery = longBreakEvery }
        let running = engine.hasRunningTimers
        if anyRunning != running { anyRunning = running }
        let enabled = engine.hasEnabledTimers
        if anyEnabled != enabled { anyEnabled = enabled }
    }
}

@MainActor
@Observable
final class AppState {
    private enum TickerMode: Equatable {
        case stopped
        case countdown
        case deadline
    }

    let menuBar = MenuBarDisplay()
    let popover: PopoverDisplay
    let notifications = NotificationManager()
    let eyeOverlay = EyeBreakOverlayController()

    private(set) var settings: AppSettings
    private(set) var launchAtLoginEnabled: Bool = false
    private(set) var launchAtLoginNote: String?
    private(set) var launchAtLoginError: String?

    @ObservationIgnored private var engine: HabitEngine
    @ObservationIgnored private let loginItem = LaunchAtLogin()
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private var tickerMode: TickerMode = .stopped
    @ObservationIgnored private var activityToken: NSObjectProtocol?
    @ObservationIgnored private var lastBackgroundSync: (date: Date, uptime: TimeInterval)?
    @ObservationIgnored private var isPopoverVisible = false
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var distributedObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var defaultsObserver: NSObjectProtocol?
    @ObservationIgnored private var pauseState = SystemPauseState()

    init() {
        AppSettings.registerDefaults()
        let settings = AppSettings()
        self.settings = settings
        let initialEngine = HabitEngine(config: settings.engineConfig, autostart: false)
        self.engine = initialEngine
        self.popover = PopoverDisplay(
            engine: initialEngine,
            longBreakEvery: max(1, settings.longBreakEvery)
        )

        refreshLaunchAtLogin()
        applyEnabledState()
        notifications.configure()
        observeSystem()
        notifications.requestAuthorizationIfNeeded()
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

    func symbol(for habit: Habit, phase: PomodoroPhase) -> String {
        switch habit {
        case .eye:
            return "eye"
        case .water:
            return "drop.fill"
        case .pomodoro:
            switch phase {
            case .focus:
                return "timer"
            case .shortBreak, .longBreak:
                return "cup.and.saucer.fill"
            }
        }
    }

    func subtitle(for habit: Habit, in display: PopoverDisplay) -> String {
        let timer = display.timerState(habit)
        guard timer.enabled else { return "Disabled" }

        let text: String
        switch habit {
        case .eye:
            text = "Every \(minutesText(timer.interval / 60)) · 20 s break"
        case .water:
            text = "Every \(minutesText(timer.interval / 60))"
        case .pomodoro:
            let every = max(1, display.longBreakEvery)
            switch display.pomodoroPhase {
            case .focus:
                let session = display.completedFocusSessions % every + 1
                text = "Focus \(minutesText(timer.interval / 60)) · session \(session) of \(every)"
            case .shortBreak:
                text = "Short break \(minutesText(timer.interval / 60))"
            case .longBreak:
                text = "Long break \(minutesText(timer.interval / 60))"
            }
        }

        return timer.isRunning ? text : "Paused · \(text)"
    }

    func setPopoverVisible(_ visible: Bool) {
        guard isPopoverVisible != visible else { return }
        isPopoverVisible = visible

        let now = Date()
        if visible {
            pauseState.isLocked = Self.screenIsLocked()
            if engine.isSystemPaused && !pauseState.shouldPause {
                mutate { $0.resumeAfterSystem(now: now) }
                return
            }
            catchUpDeadlineIfNeeded(now: now)
            syncDisplays()
        }
        reschedule(now: now)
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
        let now = Date()
        catchUpDeadlineIfNeeded(now: now)
        var copy = engine
        guard let event = copy.fire(.eye) else { return }
        engine = copy
        handle(event, forceOverlay: true)
        syncDisplays()
        reschedule(now: now)
    }

    func reloadSettings() {
        let updated = AppSettings()
        guard updated != settings else { return }

        let now = Date()
        catchUpDeadlineIfNeeded(now: now)
        settings = updated
        var copy = engine
        copy.apply(updated.engineConfig)
        copy.setEnabled(updated.eyeEnabled, for: .eye)
        copy.setEnabled(updated.waterEnabled, for: .water)
        copy.setEnabled(updated.pomodoroEnabled, for: .pomodoro)
        engine = copy
        syncDisplays()
        reschedule(now: now)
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

    private var desiredTickerMode: TickerMode {
        guard engine.hasRunningTimers else { return .stopped }
        if settings.showCountdown || isPopoverVisible {
            return .countdown
        }
        return .deadline
    }

    private func reschedule(now: Date = Date()) {
        let target = desiredTickerMode
        switch target {
        case .stopped:
            stopTicker()
            lastBackgroundSync = nil
            endActivity()
            tickerMode = .stopped

        case .countdown:
            ensureActivity()
            lastBackgroundSync = nil
            if tickerMode != .countdown || ticker == nil {
                stopTicker()
                engine.reanchor(now: now)
                let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.tick()
                    }
                }
                timer.tolerance = 0.2
                RunLoop.main.add(timer, forMode: .common)
                ticker = timer
                tickerMode = .countdown
            }

        case .deadline:
            ensureActivity()
            stopTicker()
            lastBackgroundSync = (now, ProcessInfo.processInfo.systemUptime)
            let delay = max(0.05, engine.nextFireDelay ?? 1.0)
            let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.fireDeadline()
                }
            }
            timer.tolerance = min(1.0, delay * 0.05)
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
            tickerMode = .deadline
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
    }

    private func ensureActivity() {
        guard activityToken == nil else { return }
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Habit timer tick"
        )
    }

    private func endActivity() {
        guard let token = activityToken else { return }
        ProcessInfo.processInfo.endActivity(token)
        activityToken = nil
    }

    private func observeSystem() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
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
            let token = workspaceCenter.addObserver(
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
            let token = workspaceCenter.addObserver(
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

        let distributedCenter = DistributedNotificationCenter.default()
        distributedObservers.append(
            distributedCenter.addObserver(
                forName: NSNotification.Name("com.apple.screenIsLocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.pauseState.isLocked = true
                    self?.mutate { $0.pauseForSystem(now: Date()) }
                }
            }
        )
        distributedObservers.append(
            distributedCenter.addObserver(
                forName: NSNotification.Name("com.apple.screenIsUnlocked"),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.resumeAfterSystemIfUnlocked()
                }
            }
        )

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
        if pauseState.shouldPause {
            if !engine.isSystemPaused {
                mutate { $0.pauseForSystem(now: now) }
            }
            return
        } else if engine.isSystemPaused {
            mutate { $0.resumeAfterSystem(now: now) }
        }

        guard engine.hasRunningTimers else {
            syncDisplays()
            reschedule(now: now)
            return
        }

        var copy = engine
        let events = copy.tick(now: now)
        engine = copy

        for event in events {
            handle(event)
        }

        syncDisplays()
        if !engine.hasRunningTimers {
            reschedule(now: now)
        }
    }

    private func fireDeadline() {
        let now = Date()
        pauseState.isLocked = Self.screenIsLocked()
        if pauseState.shouldPause {
            mutate { $0.pauseForSystem(now: now) }
            return
        }
        catchUpDeadlineIfNeeded(now: now)
        syncDisplays()
        reschedule(now: now)
    }

    private func catchUpDeadlineIfNeeded(now: Date) {
        guard tickerMode == .deadline, let sync = lastBackgroundSync else { return }
        lastBackgroundSync = nil

        let nowUptime = ProcessInfo.processInfo.systemUptime
        let uptimeElapsed = max(0, nowUptime - sync.uptime)
        let wallElapsed = max(0, now.timeIntervalSince(sync.date))
        let elapsed = min(uptimeElapsed, wallElapsed)
        guard elapsed > 0 else { return }

        var copy = engine
        let events = copy.advance(by: elapsed, now: now)
        engine = copy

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
        let now = Date()
        catchUpDeadlineIfNeeded(now: now)
        var copy = engine
        change(&copy)
        copy.alignClock(now: now)
        engine = copy
        syncDisplays()
        reschedule(now: now)
    }

    private func syncDisplays() {
        syncMenuBarDisplay()
        if isPopoverVisible {
            syncPopoverDisplay()
        }
    }

    private func syncMenuBarDisplay() {
        let nextSymbol: String
        let nextCountdown: String?

        if engine.hasRunningTimers, let habit = engine.nextDue {
            nextSymbol = symbol(for: habit, phase: engine.pomodoroPhase)
            nextCountdown = settings.showCountdown
                ? CountdownFormatter.string(from: engine.state(for: habit).remaining)
                : nil
        } else {
            nextSymbol = "hourglass"
            nextCountdown = nil
        }

        if menuBar.symbol != nextSymbol {
            menuBar.symbol = nextSymbol
        }
        if menuBar.countdown != nextCountdown {
            menuBar.countdown = nextCountdown
        }
    }

    private func syncPopoverDisplay() {
        popover.update(from: engine, longBreakEvery: max(1, settings.longBreakEvery))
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
