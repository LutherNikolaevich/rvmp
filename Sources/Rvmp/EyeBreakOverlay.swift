import AppKit
import RvmpCore
import SwiftUI

@MainActor
final class EyeBreakOverlayController {
    private var window: NSWindow?
    private var closingWindow: NSWindow?
    private var previousApp: NSRunningApplication?
    private var monitor: Any?
    private var autoDismiss: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?

    func show(duration: TimeInterval) {
        closeImmediately()
        guard let screen = activeScreen() else { return }
        previousApp = NSWorkspace.shared.frontmostApplication

        let window = BreakOverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.setFrame(screen.frame, display: true)
        window.contentView = NSHostingView(
            rootView: EyeBreakView(duration: duration) { [weak self] in
                self?.dismiss()
            }
        )
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(window.contentView)
        self.window = window

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            window.animator().alphaValue = 1
        }

        NSApp.activate(ignoringOtherApps: true)

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) {
            [weak self] event in
            let isEscape = event.type == .keyDown && event.keyCode == 53
            let isClick = event.type == .leftMouseDown
            guard isEscape || isClick else { return event }
            MainActor.assumeIsolated {
                self?.dismiss()
            }
            return nil
        }

        autoDismiss = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        guard let window else { return }
        self.window = nil
        closingWindow = window
        removeMonitor()
        autoDismiss?.cancel()
        autoDismiss = nil
        restorePreviousApp()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.35
            window.animator().alphaValue = 0
        }

        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.4))
            guard !Task.isCancelled else { return }
            window.contentView = nil
            window.orderOut(nil)
            window.close()
            if self?.closingWindow === window {
                self?.closingWindow = nil
            }
            self?.closeTask = nil
        }
    }

    private func restorePreviousApp() {
        defer { previousApp = nil }
        guard let previousApp,
              previousApp.bundleIdentifier != Bundle.main.bundleIdentifier
        else { return }
        _ = previousApp.activate(from: .current, options: [])
    }

    private func closeImmediately() {
        removeMonitor()
        autoDismiss?.cancel()
        autoDismiss = nil
        closeTask?.cancel()
        closeTask = nil
        previousApp = nil
        for candidate in [window, closingWindow].compactMap({ $0 }) {
            candidate.contentView = nil
            candidate.orderOut(nil)
            candidate.close()
        }
        window = nil
        closingWindow = nil
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    private func activeScreen() -> NSScreen? {
        let location = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(location) } ?? NSScreen.main
    }
}

final class BreakOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

struct EyeBreakView: View {
    let duration: TimeInterval
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ringProgress: Double = 1.0
    @State private var remainingSeconds: Int

    init(duration: TimeInterval, onDismiss: @escaping () -> Void) {
        self.duration = duration
        self.onDismiss = onDismiss
        _remainingSeconds = State(initialValue: max(0, Int(duration.rounded(.up))))
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.15), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: ringProgress)
                        .stroke(
                            .white.opacity(0.9),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text(CountdownFormatter.string(from: TimeInterval(remainingSeconds)))
                        .font(.system(size: 38, weight: .light, design: .rounded))
                        .monospacedDigit()
                }
                .frame(width: 150, height: 150)

                VStack(spacing: 8) {
                    Text("Look 20 feet away")
                        .font(.system(size: 32, weight: .medium, design: .rounded))
                    Text("Rest your eyes for \(Int(duration)) seconds")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.7))
                }

                Text("Press Esc or click to dismiss")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.45))
            }
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            onDismiss()
        }
        .task {
            let start = Date()
            if !reduceMotion && duration > 0 {
                withAnimation(.linear(duration: duration)) {
                    ringProgress = 0
                }
            }
            while !Task.isCancelled {
                let remaining = max(0, duration - Date().timeIntervalSince(start))
                let nextSeconds = max(0, Int(remaining.rounded(.up)))
                if remainingSeconds != nextSeconds {
                    remainingSeconds = nextSeconds
                }
                if reduceMotion {
                    ringProgress = duration > 0 ? remaining / duration : 0
                }
                if remaining <= 0 {
                    break
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}
