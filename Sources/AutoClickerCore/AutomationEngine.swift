import CoreGraphics
import Foundation
import Observation

private final class RunSession: @unchecked Sendable {
    private let lock = NSLock()
    private let anchor: CGPoint?
    private let tolerance: CGFloat
    private let reportInterval: DispatchTimeInterval
    private var active = true
    private var placed = false
    private var performed = 0
    private var nextReport = DispatchTime.now()

    init(anchor: CGPoint?, tolerance: CGFloat, reportInterval: DispatchTimeInterval) {
        self.anchor = anchor
        self.tolerance = tolerance
        self.reportInterval = reportInterval
    }

    func deactivate() {
        lock.lock()
        active = false
        lock.unlock()
    }

    func perform(
        limit: Int?,
        cursorLocation: () -> CGPoint?,
        body: () -> Void
    ) -> (count: Int, finished: Bool, moved: Bool, shouldReport: Bool)? {
        lock.lock()
        defer { lock.unlock() }
        guard active else { return nil }
        if let anchor, placed, let here = cursorLocation(),
           hypot(here.x - anchor.x, here.y - anchor.y) > tolerance {
            active = false
            return (performed, false, true, false)
        }
        body()
        placed = true
        performed += 1
        let finished = limit.map { performed >= $0 } ?? false
        if finished { active = false }
        let now = DispatchTime.now()
        let shouldReport = finished || now >= nextReport
        if shouldReport {
            nextReport = now + reportInterval
        }
        return (performed, finished, false, shouldReport)
    }
}

@MainActor
@Observable
public final class AutomationEngine {
    public enum Action: Sendable {
        case mouse(ClickConfig)
        case key(KeyConfig)

        var intervalMs: Int {
            switch self {
            case .mouse(let config): return config.intervalMs
            case .key(let config): return config.intervalMs
            }
        }

        var repeatMode: RepeatMode {
            switch self {
            case .mouse(let config): return config.repeatMode
            case .key(let config): return config.repeatMode
            }
        }
    }

    nonisolated public static let minimumIntervalMs = 10
    private static let statusReportInterval = DispatchTimeInterval.milliseconds(50)
    private static let movedTolerance: CGFloat = 3

    nonisolated public static func clampedInterval(_ intervalMs: Int) -> Int {
        max(intervalMs, minimumIntervalMs)
    }

    nonisolated public static func timerConfiguration(
        forIntervalMs intervalMs: Int
    ) -> (flags: DispatchSource.TimerFlags, leeway: DispatchTimeInterval) {
        let clamped = clampedInterval(intervalMs)
        if clamped < 50 {
            return (.strict, .microseconds(max(500, clamped * 50)))
        }
        return ([], .milliseconds(min(50, max(2, clamped / 20))))
    }

    public static func events(for action: Action) -> [SyntheticEvent] {
        switch action {
        case .mouse(let config):
            let location: CGPoint?
            if case .fixed(let point) = config.position { location = point } else { location = nil }
            let clicks: Int64 = config.clickType == .double ? 2 : 1
            return (1...clicks).flatMap { state in
                [true, false].map {
                    SyntheticEvent.mouse(down: $0, button: config.button, location: location, clickState: state)
                }
            }
        case .key(let config):
            return [true, false].map {
                SyntheticEvent.key(down: $0, keyCode: config.keyCode, flags: config.modifiers)
            }
        }
    }

    public private(set) var isRunning = false
    public private(set) var actionCount = 0

    @ObservationIgnored public var onStateChange: (() -> Void)?

    @ObservationIgnored private let poster: EventPosting
    @ObservationIgnored private let queue = DispatchQueue(label: "autoclicker.engine", qos: .userInteractive)
    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var session: RunSession?

    public init(poster: EventPosting) {
        self.poster = poster
    }

    public func start(_ action: Action, startDelay: TimeInterval = 0) {
        guard !isRunning else { return }
        let anchor: CGPoint? = if case .mouse(let config) = action, case .fixed(let point) = config.position {
            point
        } else {
            nil
        }
        let session = RunSession(
            anchor: anchor,
            tolerance: Self.movedTolerance,
            reportInterval: Self.statusReportInterval
        )
        let events = Self.events(for: action)
        let limit = action.repeatMode.limit
        let poster = self.poster
        let timer = Self.makeTimer(
            queue: queue,
            startDelay: startDelay,
            intervalMs: Self.clampedInterval(action.intervalMs),
            session: session,
            limit: limit,
            poster: poster,
            events: events,
            onMoved: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.halt(session)
                }
            },
            onReport: { [weak self] count, finished in
                Task { @MainActor [weak self] in
                    self?.record(count, finished: finished, from: session)
                }
            }
        )
        self.session = session
        self.timer = timer
        actionCount = 0
        isRunning = true
        timer.resume()
        onStateChange?()
    }

    public func stop() {
        guard let session else { return }
        session.deactivate()
        finish()
    }

    private func record(_ count: Int, finished: Bool, from source: RunSession) {
        guard session === source else { return }
        let countChanged = actionCount != count
        actionCount = count
        if finished {
            finish()
        } else if countChanged {
            onStateChange?()
        }
    }

    private func halt(_ source: RunSession) {
        guard session === source else { return }
        finish()
    }

    private func finish() {
        timer?.cancel()
        timer = nil
        session = nil
        isRunning = false
        onStateChange?()
    }

    nonisolated private static func makeTimer(
        queue: DispatchQueue,
        startDelay: TimeInterval,
        intervalMs: Int,
        session: RunSession,
        limit: Int?,
        poster: EventPosting,
        events: [SyntheticEvent],
        onMoved: @escaping @Sendable () -> Void,
        onReport: @escaping @Sendable (Int, Bool) -> Void
    ) -> DispatchSourceTimer {
        let config = timerConfiguration(forIntervalMs: intervalMs)
        let timer = DispatchSource.makeTimerSource(flags: config.flags, queue: queue)
        timer.schedule(
            deadline: .now() + max(0, startDelay),
            repeating: .milliseconds(intervalMs),
            leeway: config.leeway
        )
        timer.setEventHandler {
            guard let result = session.perform(
                limit: limit,
                cursorLocation: { poster.cursorLocation },
                body: { events.forEach(poster.post) }
            ) else { return }

            if result.moved {
                timer.cancel()
                onMoved()
                return
            }

            if result.finished { timer.cancel() }
            guard result.shouldReport else { return }
            onReport(result.count, result.finished)
        }
        return timer
    }
}
