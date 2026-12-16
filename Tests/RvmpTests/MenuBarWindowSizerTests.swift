import AppKit
import CoreGraphics
import Foundation
import Observation
import SwiftUI
import XCTest
@testable import Rvmp

@MainActor
@Observable
private final class ToggleState {
    var expanded = false
}

private struct SizerTestContainer: View {
    let controller: AutoClickerController
    let toggleState: ToggleState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AutoClickerSection(
                controller: controller,
                initiallyExpanded: toggleState.expanded
            )
            .id(toggleState.expanded)
        }
        .frame(width: 368)
        .padding(.vertical, 4)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { proxy in
                MenuBarWindowSizer(contentSize: proxy.size)
            }
        )
    }
}

@MainActor
final class MenuBarWindowSizerTests: XCTestCase {
    private func pumpLayout(
        hosting: NSHostingView<SizerTestContainer>,
        window: NSWindow,
        timeout: TimeInterval = 1.0,
        until condition: () -> Bool
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            hosting.layoutSubtreeIfNeeded()
            window.layoutIfNeeded()
            if condition() {
                return
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    func testResizedFramePreservesTopEdgeWhenGrowingAndShrinking() {
        let initial = NSRect(x: 500, y: 600, width: 368, height: 200)

        let grown = MenuBarWindowSizer.resizedFrame(
            currentFrame: initial,
            targetFrameSize: NSSize(width: 368, height: 360)
        )
        XCTAssertEqual(grown, NSRect(x: 500, y: 440, width: 368, height: 360))
        XCTAssertEqual(grown?.maxY, initial.maxY)

        let shrunk = MenuBarWindowSizer.resizedFrame(
            currentFrame: grown!,
            targetFrameSize: NSSize(width: 368, height: 200)
        )
        XCTAssertEqual(shrunk, initial)
        XCTAssertEqual(shrunk?.maxY, initial.maxY)

        XCTAssertNil(
            MenuBarWindowSizer.resizedFrame(
                currentFrame: initial,
                targetFrameSize: NSSize(width: 368.4, height: 200.4)
            )
        )

        XCTAssertNil(
            MenuBarWindowSizer.resizedFrame(
                currentFrame: .zero,
                targetFrameSize: NSSize(width: 368, height: 200)
            )
        )
        XCTAssertNil(
            MenuBarWindowSizer.resizedFrame(
                currentFrame: initial,
                targetFrameSize: NSSize(width: 0, height: 200)
            )
        )
        XCTAssertNil(
            MenuBarWindowSizer.resizedFrame(
                currentFrame: initial,
                targetFrameSize: NSSize(width: 368, height: 0)
            )
        )
    }

    func testMenuBarWindowSizerResizesNonAutoResizingWindowWhenContentExpandsAndCollapses() {
        let (defaults, suiteName) = makeTestDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let state = AppState(
            defaults: defaults,
            defaultsCenter: NotificationCenter(),
            distributedCenter: NotificationCenter(),
            observeWorkspace: false,
            configureNotifications: false,
            configureHotkeys: false,
            autoClickerPoster: RecordingPoster(),
            accessibilityTrustCheck: { true }
        )
        defer { state.invalidate() }

        let toggleState = ToggleState()
        let hosting = NSHostingView(
            rootView: SizerTestContainer(
                controller: state.autoClicker,
                toggleState: toggleState
            )
        )
        hosting.sizingOptions = []

        let initialRect = NSRect(x: 500, y: 600, width: 368, height: 80)
        let window = NSWindow(
            contentRect: initialRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting

        pumpLayout(hosting: hosting, window: window) {
            window.frame.height > 40 && abs(window.frame.height - hosting.fittingSize.height) <= 1.0
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        hosting.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()

        let collapsedFrame = window.frame
        let expectedTopY = collapsedFrame.maxY
        window.minSize = collapsedFrame.size
        window.maxSize = collapsedFrame.size

        toggleState.expanded = true
        pumpLayout(hosting: hosting, window: window) {
            window.frame.height > collapsedFrame.height + 100
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        hosting.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()

        let expandedFrame = window.frame
        XCTAssertGreaterThan(expandedFrame.height, collapsedFrame.height + 100)
        XCTAssertEqual(expandedFrame.maxY, expectedTopY, accuracy: 0.5)

        toggleState.expanded = false
        pumpLayout(hosting: hosting, window: window) {
            abs(window.frame.height - collapsedFrame.height) <= 1.0
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        hosting.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()

        let recollapsedFrame = window.frame
        XCTAssertEqual(recollapsedFrame.height, collapsedFrame.height, accuracy: 1.0)
        XCTAssertEqual(recollapsedFrame.maxY, expectedTopY, accuracy: 0.5)
    }
}
