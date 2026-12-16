import AppKit
import CoreGraphics
import Foundation
import RvmpCore

struct ControlReply: Sendable {
    let text: String
    let shouldStop: Bool
}

final class Session: @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "rvmp.session")
    private let notifier: Notifier
    private var engine: HabitEngine
    private var timer: DispatchSourceTimer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    init(config: CLIConfig) {
        var engine = HabitEngine(config: config.engineConfig, now: Date(), autostart: true)
        engine.setEnabled(config.eyeEnabled, for: .eye)
        engine.setEnabled(config.waterEnabled, for: .water)
        engine.setEnabled(config.pomodoroEnabled, for: .pomodoro)
        self.engine = engine
        self.notifier = Notifier(sound: config.notificationSound)
    }

    func start() {
        observeSystem()
        lock.lock()
        writeStatusLocked()
        lock.unlock()
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        source.setEventHandler { [weak self] in
            self?.tick()
        }
        timer = source
        source.resume()
    }

    func shutdown() {
        timer?.cancel()
        timer = nil
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for token in workspaceObservers {
            workspaceCenter.removeObserver(token)
        }
        workspaceObservers = []
        let distributedCenter = DistributedNotificationCenter.default()
        for token in distributedObservers {
            distributedCenter.removeObserver(token)
        }
        distributedObservers = []
    }

    func handle(_ command: String) -> ControlReply {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let name = parts.first else {
            return ControlReply(text: "error: unknown command", shouldStop: false)
        }
        lock.lock()
        defer { lock.unlock() }
        switch name {
        case "status":
            return ControlReply(text: statusLineLocked(), shouldStop: false)
        case "pause":
            engine.pauseAll()
            return ControlReply(text: "ok", shouldStop: false)
        case "resume":
            engine.resumeAll()
            return ControlReply(text: "ok", shouldStop: false)
        case "stop":
            return ControlReply(text: "ok", shouldStop: true)
        case "snooze":
            guard parts.count == 1 || parts.count == 2 else {
                return ControlReply(text: "error: unknown command", shouldStop: false)
            }
            let minutes: Double
            if parts.count == 1 {
                minutes = 10
            } else if let value = Double(parts[1]),
                      value.isFinite,
                      value >= 1,
                      value <= 1440 {
                minutes = value
            } else {
                return ControlReply(text: "error: invalid minutes", shouldStop: false)
            }
            engine.snoozeAll(by: minutes * 60)
            return ControlReply(text: "ok", shouldStop: false)
        default:
            return ControlReply(text: "error: unknown command", shouldStop: false)
        }
    }

    private func tick() {
        lock.lock()
        defer { lock.unlock() }
        let elapsed = engine.tick(now: Date())
        var lines: [String] = []
        for event in elapsed {
            let message = describe(event)
            lines.append("\(message.title): \(message.body)")
            notifier.notify(title: message.title, body: message.body)
        }
        writeStatusLocked(events: lines)
    }

    private func writeStatusLocked(events: [String] = []) {
        let line = statusLineLocked()
        var output = "\r\u{1B}[K"
        for event in events {
            output += event + "\n"
        }
        output += line
        FileHandle.standardOutput.write(Data(output.utf8))
    }

    private func statusLineLocked() -> String {
        var parts: [String] = []
        if engine.eye.enabled {
            parts.append("eye \(CountdownFormatter.string(from: engine.eye.remaining))")
        }
        if engine.water.enabled {
            parts.append("water \(CountdownFormatter.string(from: engine.water.remaining))")
        }
        if engine.pomodoro.enabled {
            parts.append("pomodoro \(phaseLabel(engine.pomodoroPhase)) \(CountdownFormatter.string(from: engine.pomodoro.remaining))")
        }
        var line = parts.joined(separator: "   ")
        if !engine.hasRunningTimers {
            line += "  [paused]"
        }
        return line
    }

    private func phaseLabel(_ phase: PomodoroPhase) -> String {
        switch phase {
        case .focus:
            return "focus"
        case .shortBreak:
            return "short break"
        case .longBreak:
            return "long break"
        }
    }

    private func describe(_ event: HabitEvent) -> (title: String, body: String) {
        switch event {
        case .eyeDue:
            return ("Eye break", "Look 20 feet away for 20 seconds.")
        case .waterDue:
            return ("Water", "Time to drink some water.")
        case .pomodoroPhaseEnded(let phase):
            switch phase {
            case .focus:
                return ("Pomodoro", "Focus session complete.")
            case .shortBreak, .longBreak:
                return ("Pomodoro", "Break complete.")
            }
        }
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
                queue: nil
            ) { [weak self] _ in
                self?.pauseForSystem()
            }
            workspaceObservers.append(token)
        }
        for name in resumeNames {
            let token = workspaceCenter.addObserver(
                forName: name,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.resumeAfterSystemIfUnlocked()
            }
            workspaceObservers.append(token)
        }

        let distributedCenter = DistributedNotificationCenter.default()
        let lockToken = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.pauseForSystem()
        }
        distributedObservers.append(lockToken)

        let unlockToken = distributedCenter.addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.resumeAfterSystem()
        }
        distributedObservers.append(unlockToken)
    }

    private func pauseForSystem() {
        lock.lock()
        defer { lock.unlock() }
        engine.pauseForSystem(now: Date())
    }

    private func resumeForSystem() {
        lock.lock()
        defer { lock.unlock() }
        engine.resumeAfterSystem(now: Date())
    }

    private func resumeAfterSystemIfUnlocked() {
        guard !Self.screenIsLocked() else { return }
        resumeForSystem()
    }

    private func resumeAfterSystem() {
        resumeForSystem()
    }

    private static func screenIsLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        return session["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
