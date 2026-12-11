import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import RvmpCore

final class SymbolTests: XCTestCase {
    func testHabitSymbolsMatchStandardizedFilledStyle() {
        XCTAssertEqual(AppSymbol.habit(.eye), "eye.fill")
        XCTAssertEqual(AppSymbol.habit(.water), "drop.fill")
        XCTAssertEqual(AppSymbol.habit(.pomodoro, pomodoroPhase: .focus), "stopwatch.fill")
        XCTAssertEqual(AppSymbol.habit(.pomodoro, pomodoroPhase: .shortBreak), "cup.and.saucer.fill")
        XCTAssertEqual(AppSymbol.habit(.pomodoro, pomodoroPhase: .longBreak), "cup.and.saucer.fill")
        XCTAssertEqual(AppSymbol.reset, "arrow.counterclockwise.circle.fill")
    }

    #if canImport(AppKit)
    func testAllAppSymbolsResolveAsSystemImages() {
        for name in AppSymbol.all {
            XCTAssertNotNil(
                NSImage(systemSymbolName: name, accessibilityDescription: nil),
                "Missing SF Symbol: \(name)"
            )
        }
    }
    #endif
}
