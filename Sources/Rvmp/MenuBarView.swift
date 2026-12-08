import AppKit
import RvmpCore
import SwiftUI

extension Habit {
    var tint: Color {
        switch self {
        case .eye:
            return .teal
        case .water:
            return .blue
        case .pomodoro:
            return .orange
        }
    }
}

struct MenuBarLabel: View {
    let display: MenuBarDisplay

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: display.symbol)
            if let countdown = display.countdown {
                Text(countdown)
                    .monospacedDigit()
            }
        }
    }
}

struct MenuBarView: View {
    let state: AppState

    @Environment(\.openSettings) private var openSettings
    @State private var showCustomStart = false

    private var popover: PopoverDisplay {
        state.popover
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Habit.allCases, id: \.self) { habit in
                HabitRow(state: state, popover: popover, habit: habit)
                if habit != Habit.allCases.last {
                    Divider()
                        .padding(.leading, 44)
                }
            }

            Divider()

            HStack(spacing: 8) {
                Button {
                    if popover.anyRunning {
                        state.pauseAll()
                    } else {
                        state.startAll()
                    }
                } label: {
                    Label(
                        popover.anyRunning ? "Pause all" : "Start all",
                        systemImage: popover.anyRunning ? "pause.fill" : "play.fill"
                    )
                }

                Button {
                    showCustomStart = true
                } label: {
                    Label("Custom…", systemImage: "slider.horizontal.3")
                }
                .help("Start all with custom durations")

                Spacer(minLength: 0)

                Button {
                    state.snoozeAll()
                } label: {
                    Label("Snooze 10m", systemImage: "clock.arrow.circlepath")
                }

                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .keyboardShortcut(",", modifiers: .command)
                .help("Settings (⌘,)")

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .keyboardShortcut("q", modifiers: .command)
                .help("Quit (⌘Q)")
            }
            .font(.system(size: 12))
            .buttonStyle(.borderless)
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 330)
        .padding(.vertical, 4)
        .background {
            WindowVisibilityObserver { visible in
                state.setPopoverVisible(visible)
            }
        }
        .onAppear {
            state.setPopoverVisible(true)
        }
        .onDisappear {
            state.setPopoverVisible(false)
        }
        .sheet(isPresented: $showCustomStart) {
            CustomStartSheet(state: state)
        }
    }
}

private struct HabitRow: View {
    let state: AppState
    let popover: PopoverDisplay
    let habit: Habit

    private var timer: TimerState {
        popover.timerState(habit)
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbol(for: habit, phase: popover.pomodoroPhase))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(timer.enabled ? habit.tint : Color.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(state.title(for: habit))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer(minLength: 0)
                    Text(timer.enabled ? CountdownFormatter.string(from: timer.remaining) : "Off")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(timer.enabled ? Color.primary : Color.secondary)
                }

                Text(state.subtitle(for: habit, in: popover))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                ProgressView(value: timer.progress)
                    .progressViewStyle(.linear)
                    .tint(habit.tint)
                    .frame(height: 3)
                    .scaleEffect(x: 1, y: 0.7, anchor: .center)
                    .opacity(timer.enabled ? (timer.isRunning ? 1 : 0.5) : 0.25)
            }

            HStack(spacing: 4) {
                Button {
                    state.toggle(habit)
                } label: {
                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                }
                .help(timer.isRunning ? "Pause" : "Start")
                .disabled(!timer.enabled)

                Button {
                    state.skip(habit)
                } label: {
                    Image(systemName: "forward.end.fill")
                }
                .help("Skip")
                .disabled(!timer.enabled)

                if habit == .eye {
                    Button {
                        state.breakNow()
                    } label: {
                        Image(systemName: "eye.fill")
                    }
                    .help("Break now")
                    .disabled(!timer.enabled)
                }
            }
            .font(.system(size: 11))
            .buttonStyle(.borderless)
            .controlSize(.small)
            .frame(width: habit == .eye ? 66 : 44, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct WindowVisibilityObserver: NSViewRepresentable {
    let onVisibilityChange: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onVisibilityChange = onVisibilityChange
        return view
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.onVisibilityChange = onVisibilityChange
    }

    final class ObserverView: NSView {
        var onVisibilityChange: (@MainActor (Bool) -> Void)?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            clearObservers()

            guard let window else {
                Task { @MainActor [weak self] in
                    self?.onVisibilityChange?(false)
                }
                return
            }

            let center = NotificationCenter.default
            let names: [Notification.Name] = [
                NSWindow.didBecomeKeyNotification,
                NSWindow.didResignKeyNotification,
                NSWindow.didChangeOcclusionStateNotification,
                NSWindow.willCloseNotification
            ]
            for name in names {
                let token = center.addObserver(
                    forName: name,
                    object: window,
                    queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.reportVisibility()
                    }
                }
                observers.append(token)
            }

            Task { @MainActor [weak self] in
                self?.reportVisibility()
            }
        }

        private func reportVisibility() {
            let visible = window.map { $0.isVisible && $0.occlusionState.contains(.visible) } ?? false
            onVisibilityChange?(visible)
        }

        private func clearObservers() {
            let center = NotificationCenter.default
            for token in observers {
                center.removeObserver(token)
            }
            observers.removeAll()
        }
    }
}

private struct CustomStartSheet: View {
    let state: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var eyeMinutes = 20
    @State private var waterMinutes = 45
    @State private var focusMinutes = 25

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Start all with custom durations")
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                field("Eye break", value: $eyeMinutes)
                field("Water", value: $waterMinutes)
                field("Focus", value: $focusMinutes)
            }

            HStack {
                Spacer(minLength: 0)
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Start all") {
                    state.startAll(customMinutes: [
                        .eye: Double(clamped(eyeMinutes)),
                        .water: Double(clamped(waterMinutes)),
                        .pomodoro: Double(clamped(focusMinutes))
                    ])
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 280)
        .onAppear {
            eyeMinutes = Self.minutes(state.settings.eyeMinutes)
            waterMinutes = Self.minutes(state.settings.waterMinutes)
            focusMinutes = Self.minutes(state.settings.focusMinutes)
        }
    }

    private func field(_ title: String, value: Binding<Int>) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 78, alignment: .leading)
            TextField("", value: value, format: .number)
                .frame(width: 52)
                .multilineTextAlignment(.trailing)
            Stepper("", value: value, in: 1...600)
                .labelsHidden()
            Text("min")
                .foregroundStyle(.secondary)
        }
    }

    private func clamped(_ value: Int) -> Int {
        min(max(value, 1), 600)
    }

    private static func minutes(_ value: Double) -> Int {
        min(max(Int(value.rounded()), 1), 600)
    }
}
