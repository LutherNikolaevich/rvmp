import CoreGraphics
import Foundation
import XCTest
@testable import AutoClickerCore

private final class MockPoster: EventPosting, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [SyntheticEvent] = []
    private var cursor: CGPoint?

    var events: [SyntheticEvent] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var cursorLocation: CGPoint? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return cursor
        }
        set {
            lock.lock()
            cursor = newValue
            lock.unlock()
        }
    }

    func post(_ event: SyntheticEvent) {
        lock.lock()
        recorded.append(event)
        lock.unlock()
    }
}

final class AutomationEngineTests: XCTestCase {
    private func waitUntil(timeout: TimeInterval = 3, _ condition: @Sendable () async -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while await !condition() && Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    private func sleep(milliseconds: UInt64) async {
        try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
    }

    func testIntervalBelowMinimumIsClamped() async {
        let poster = MockPoster()
        let engine = await MainActor.run {
            XCTAssertEqual(AutomationEngine.clampedInterval(1), 10)
            XCTAssertEqual(AutomationEngine.clampedInterval(100), 100)
            return AutomationEngine(poster: poster)
        }

        await MainActor.run {
            engine.start(.mouse(ClickConfig(intervalMs: 1)))
        }
        await sleep(milliseconds: 200)
        let count = await MainActor.run {
            engine.stop()
            return engine.actionCount
        }
        XCTAssertLessThanOrEqual(count, 30)
        XCTAssertGreaterThan(count, 0)
    }

    func testRepeatTimesPostsExactlyNThenStops() async {
        let poster = MockPoster()
        let engine = await MainActor.run { AutomationEngine(poster: poster) }
        await MainActor.run {
            engine.start(.mouse(ClickConfig(intervalMs: 10, repeatMode: .times(5))))
        }
        await waitUntil { await MainActor.run { !engine.isRunning } }
        await sleep(milliseconds: 100)

        let (running, count) = await MainActor.run {
            let r = engine.isRunning
            let c = engine.actionCount
            engine.stop()
            return (r, c)
        }
        XCTAssertFalse(running)
        XCTAssertEqual(count, 5)
        XCTAssertEqual(poster.events.count, 10)
    }

    func testDoubleClickPostsFourEventsWithClickStates() async {
        let poster = MockPoster()
        let engine = await MainActor.run { AutomationEngine(poster: poster) }
        await MainActor.run {
            engine.start(.mouse(ClickConfig(clickType: .double, intervalMs: 10, repeatMode: .times(1))))
        }
        await waitUntil { await MainActor.run { !engine.isRunning } }
        await MainActor.run { engine.stop() }

        XCTAssertEqual(poster.events, [
            .mouse(down: true, button: .left, location: nil, clickState: 1),
            .mouse(down: false, button: .left, location: nil, clickState: 1),
            .mouse(down: true, button: .left, location: nil, clickState: 2),
            .mouse(down: false, button: .left, location: nil, clickState: 2),
        ])
    }

    func testKeyboardActionCarriesModifierFlags() async {
        let poster = MockPoster()
        let engine = await MainActor.run { AutomationEngine(poster: poster) }
        let flags: CGEventFlags = [.maskCommand, .maskShift]
        await MainActor.run {
            engine.start(.key(KeyConfig(keyCode: 0, modifiers: flags, intervalMs: 10, repeatMode: .times(1))))
        }
        await waitUntil { await MainActor.run { !engine.isRunning } }
        await MainActor.run { engine.stop() }

        XCTAssertEqual(poster.events, [
            .key(down: true, keyCode: 0, flags: flags),
            .key(down: false, keyCode: 0, flags: flags),
        ])
    }

    func testMovingTheMouseStopsAFixedPositionRun() async {
        let poster = MockPoster()
        let engine = await MainActor.run { AutomationEngine(poster: poster) }
        let anchor = CGPoint(x: 100, y: 100)
        poster.cursorLocation = anchor
        await MainActor.run {
            engine.start(.mouse(ClickConfig(intervalMs: 10, position: .fixed(anchor))))
        }
        await waitUntil { poster.events.count >= 4 }
        poster.cursorLocation = CGPoint(x: 101, y: 102)
        await sleep(milliseconds: 50)
        let runningBeforeMove = await MainActor.run { engine.isRunning }
        XCTAssertTrue(runningBeforeMove)

        poster.cursorLocation = CGPoint(x: 400, y: 300)
        await waitUntil { await MainActor.run { !engine.isRunning } }
        let countAtStop = poster.events.count
        await sleep(milliseconds: 100)

        let running = await MainActor.run {
            let r = engine.isRunning
            engine.stop()
            return r
        }
        XCTAssertFalse(running)
        XCTAssertEqual(poster.events.count, countAtStop)
    }

    func testStopHaltsPostingImmediately() async {
        let poster = MockPoster()
        let engine = await MainActor.run { AutomationEngine(poster: poster) }
        await MainActor.run {
            engine.start(.mouse(ClickConfig(intervalMs: 10)))
        }
        await waitUntil { poster.events.count >= 6 }
        await MainActor.run { engine.stop() }
        let countAtStop = poster.events.count
        await sleep(milliseconds: 100)

        let running = await MainActor.run { engine.isRunning }
        XCTAssertFalse(running)
        XCTAssertEqual(poster.events.count, countAtStop)
    }

    func testKeyCodeMapNames() {
        XCTAssertEqual(KeyCodeMap.name(for: 0), "A")
        XCTAssertEqual(KeyCodeMap.name(for: 36), "Return")
        XCTAssertEqual(KeyCodeMap.name(for: 49), "Space")
        XCTAssertEqual(KeyCodeMap.name(for: 53), "Esc")
        XCTAssertEqual(KeyCodeMap.name(for: 97), "F6")
        XCTAssertEqual(KeyCodeMap.name(for: 255), "Key 255")
    }

    func testTimerConfigurationTunesFlagsAndLeewayByInterval() {
        let c1 = AutomationEngine.timerConfiguration(forIntervalMs: 1)
        XCTAssertEqual(c1.flags, .strict)
        XCTAssertEqual(c1.leeway, .microseconds(500))

        let c20 = AutomationEngine.timerConfiguration(forIntervalMs: 20)
        XCTAssertEqual(c20.flags, .strict)
        XCTAssertEqual(c20.leeway, .microseconds(1000))

        let c40 = AutomationEngine.timerConfiguration(forIntervalMs: 40)
        XCTAssertEqual(c40.flags, .strict)
        XCTAssertEqual(c40.leeway, .microseconds(2000))

        let c50 = AutomationEngine.timerConfiguration(forIntervalMs: 50)
        XCTAssertEqual(c50.flags, [])
        XCTAssertEqual(c50.leeway, .milliseconds(2))

        let c100 = AutomationEngine.timerConfiguration(forIntervalMs: 100)
        XCTAssertEqual(c100.flags, [])
        XCTAssertEqual(c100.leeway, .milliseconds(5))

        let c1000 = AutomationEngine.timerConfiguration(forIntervalMs: 1000)
        XCTAssertEqual(c1000.flags, [])
        XCTAssertEqual(c1000.leeway, .milliseconds(50))

        let c5000 = AutomationEngine.timerConfiguration(forIntervalMs: 5000)
        XCTAssertEqual(c5000.flags, [])
        XCTAssertEqual(c5000.leeway, .milliseconds(50))
    }

    func testCGEventPosterReusesSingleEventSource() {
        let poster = CGEventPoster()
        let copy = poster
        if let source = poster.eventSource {
            XCTAssertTrue(source === copy.eventSource)
        }
    }
}
