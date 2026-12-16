import AutoClickerCore
import CoreGraphics
import Foundation

func makeTestDefaults() -> (defaults: UserDefaults, suiteName: String) {
    let suiteName = "com.mcvoid.rvmp.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    return (defaults, suiteName)
}

final class RecordingPoster: EventPosting, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [SyntheticEvent] = []

    var cursorLocation: CGPoint? { nil }

    var eventCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return recorded.count
    }

    func post(_ event: SyntheticEvent) {
        lock.lock()
        recorded.append(event)
        lock.unlock()
    }
}
