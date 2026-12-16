import AppKit
import RvmpCore
import SwiftUI

struct MenuBarLabel: View {
    let state: AppState

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: state.menuBarSymbol)
            if let countdown = state.menuBarCountdownText {
                Text(countdown)
                    .monospacedDigit()
            }
        }
        .onAppear {
            state.presentOnboardingIfNeeded()
        }
    }
}

struct MenuBarView: View {
    let state: AppState

    @Environment(\.openSettings) private var openSettings
    @State private var showCustomStart = false

    var body: some View {
        let enabledHabits = state.enabledHabits

        VStack(alignment: .leading, spacing: 0) {
            if !state.anyFeatureEnabled {
                VStack(spacing: 10) {
                    Text("No modules enabled")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Pick the timers or tools you want to use.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("Choose modules…") {
                        state.showOnboarding()
                    }
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: 2) {
                    ForEach(enabledHabits, id: \.self) { habit in
                        HabitRow(state: state, habit: habit)
                    }
                }
                .padding(.horizontal, 6)

                if state.settings.autoClickerEnabled {
                    if !enabledHabits.isEmpty {
                        Divider()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                    }
                    AutoClickerSection(
                        controller: state.autoClicker,
                        initiallyExpanded: enabledHabits.isEmpty
                    )
                }
            }

            Divider()

            HStack(spacing: 8) {
                if !enabledHabits.isEmpty {
                    Button {
                        if state.anyRunning {
                            state.pauseAll()
                        } else if state.hasPartiallyElapsedTimers {
                            state.resumeAll()
                        } else {
                            state.startAll()
                        }
                    } label: {
                        Label(
                            state.anyRunning
                                ? "Pause all"
                                : (state.hasPartiallyElapsedTimers ? "Resume all" : "Start all"),
                            systemImage: state.anyRunning ? AppSymbol.pause : AppSymbol.play
                        )
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    if !enabledHabits.isEmpty {
                        Menu {
                            Button {
                                state.snoozeAll()
                            } label: {
                                Label("Snooze 10 min", systemImage: AppSymbol.snooze)
                            }

                            Button {
                                showCustomStart = true
                            } label: {
                                Label("Custom durations…", systemImage: AppSymbol.custom)
                            }

                            if !state.anyRunning && state.hasPartiallyElapsedTimers {
                                Divider()
                                Button {
                                    state.resetAll()
                                } label: {
                                    Label("Reset all", systemImage: AppSymbol.reset)
                                }
                            }
                        } label: {
                            Image(systemName: AppSymbol.more)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("More timer actions")
                        .accessibilityLabel("More timer actions")
                    }

                    Button {
                        NSApp.activate(ignoringOtherApps: true)
                        openSettings()
                    } label: {
                        Image(systemName: AppSymbol.settings)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .keyboardShortcut(",", modifiers: .command)
                    .help("Settings (⌘,)")
                    .accessibilityLabel("Settings")

                    Button {
                        NSApp.terminate(nil)
                    } label: {
                        Image(systemName: AppSymbol.quit)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .keyboardShortcut("q", modifiers: .command)
                    .help("Quit (⌘Q)")
                    .accessibilityLabel("Quit")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .buttonStyle(.borderless)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .frame(width: 296)
        .padding(.vertical, 6)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { proxy in
                MenuBarWindowSizer(contentSize: proxy.size)
            }
        )
        .onAppear {
            state.setPopoverOpen(true)
        }
        .onDisappear {
            state.setPopoverOpen(false)
        }
        .sheet(isPresented: $showCustomStart) {
            CustomStartSheet(state: state)
        }
    }
}

struct MenuBarWindowSizer: NSViewRepresentable {
    let contentSize: CGSize

    static func resizedFrame(
        currentFrame: NSRect,
        targetFrameSize: NSSize
    ) -> NSRect? {
        guard currentFrame.width > 0,
              currentFrame.height > 0,
              targetFrameSize.width > 0,
              targetFrameSize.height > 0 else {
            return nil
        }

        guard abs(currentFrame.height - targetFrameSize.height) > 0.5
                || abs(currentFrame.width - targetFrameSize.width) > 0.5 else {
            return nil
        }

        return NSRect(
            x: currentFrame.origin.x,
            y: currentFrame.maxY - targetFrameSize.height,
            width: targetFrameSize.width,
            height: targetFrameSize.height
        )
    }

    func makeNSView(context: Context) -> SizerNSView {
        SizerNSView()
    }

    func updateNSView(_ nsView: SizerNSView, context: Context) {
        nsView.update(targetSize: contentSize)
    }

    final class SizerNSView: NSView {
        private var targetSize: CGSize = .zero
        private var pendingResize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scheduleResize()
        }

        func update(targetSize: CGSize) {
            self.targetSize = targetSize
            scheduleResize()
        }

        private func scheduleResize() {
            guard !pendingResize else { return }
            pendingResize = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingResize = false
                self.applyResize()
            }
        }

        private func applyResize() {
            guard let window, targetSize.width > 0, targetSize.height > 0 else { return }
            let targetFrameSize = window.frameRect(
                forContentRect: NSRect(origin: .zero, size: targetSize)
            ).size
            guard let newFrame = MenuBarWindowSizer.resizedFrame(
                currentFrame: window.frame,
                targetFrameSize: targetFrameSize
            ) else {
                return
            }

            if window.minSize.width > targetFrameSize.width {
                window.minSize.width = targetFrameSize.width
            }
            if window.minSize.height > targetFrameSize.height {
                window.minSize.height = targetFrameSize.height
            }
            if window.maxSize.width < targetFrameSize.width {
                window.maxSize.width = targetFrameSize.width
            }
            if window.maxSize.height < targetFrameSize.height {
                window.maxSize.height = targetFrameSize.height
            }

            window.setFrame(newFrame, display: true)
            window.invalidateShadow()
        }
    }
}

private struct HabitRow: View {
    private enum SecondaryAction: Hashable {
        case breakNow
        case skip
    }

    let state: AppState
    let habit: Habit

    @State private var isHovered = false
    @FocusState private var focusedSecondary: SecondaryAction?

    private var timer: TimerState {
        state.timerState(habit)
    }

    private var showSecondary: Bool {
        isHovered || focusedSecondary != nil
    }

    private var rowTitle: String {
        guard habit == .pomodoro else { return state.title(for: habit) }
        switch state.engine.pomodoroPhase {
        case .focus:
            return state.title(for: habit)
        case .shortBreak:
            return "Short break"
        case .longBreak:
            return "Long break"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.symbol(for: habit))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(timer.isRunning ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(width: 18)

            Text(rowTitle)
                .font(.system(size: 13, weight: timer.isRunning ? .medium : .regular))
                .foregroundStyle(timer.isRunning ? .primary : .secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                if habit == .eye {
                    Button {
                        state.breakNow()
                    } label: {
                        Image(systemName: AppSymbol.eye)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .focused($focusedSecondary, equals: .breakNow)
                    .help("Break now")
                    .accessibilityLabel("Take eye break now")
                }

                Button {
                    state.skip(habit)
                } label: {
                    Image(systemName: AppSymbol.skip)
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .focused($focusedSecondary, equals: .skip)
                .help("Skip")
                .accessibilityLabel("Skip \(state.title(for: habit))")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .buttonStyle(.borderless)
            .controlSize(.small)
            .opacity(showSecondary ? 1 : 0)
            .allowsHitTesting(showSecondary)

            Text(CountdownFormatter.string(from: timer.remaining))
                .font(.system(size: 13, weight: timer.isRunning ? .medium : .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(timer.isRunning ? .primary : .secondary)
                .frame(minWidth: 42, alignment: .trailing)

            Button {
                state.toggle(habit)
            } label: {
                Image(systemName: timer.isRunning ? AppSymbol.pause : AppSymbol.play)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .font(.system(size: 11))
            .foregroundStyle(timer.isRunning ? .primary : .secondary)
            .buttonStyle(.borderless)
            .controlSize(.small)
            .help(timer.isRunning ? "Pause" : "Start")
            .accessibilityLabel("\(timer.isRunning ? "Pause" : "Start") \(state.title(for: habit))")
            .accessibilityValue(CountdownFormatter.string(from: timer.remaining))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(isHovered ? 0.06 : 0))
        )
        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .onHover { isHovered = $0 }
        .help(state.subtitle(for: habit))
        .contextMenu {
            Button(timer.isRunning ? "Pause" : "Start") {
                state.toggle(habit)
            }
            Button("Skip") {
                state.skip(habit)
            }
            if habit == .eye {
                Button("Break now") {
                    state.breakNow()
                }
            }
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
                if state.settings.eyeEnabled {
                    field("Eye break", value: $eyeMinutes)
                }
                if state.settings.waterEnabled {
                    field("Water", value: $waterMinutes)
                }
                if state.settings.pomodoroEnabled {
                    field("Focus", value: $focusMinutes)
                }
            }

            HStack {
                Spacer(minLength: 0)
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Start all") {
                    state.startAllWithCustomMinutes(
                        eye: eyeMinutes,
                        water: waterMinutes,
                        focus: focusMinutes
                    )
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 280)
        .onAppear {
            eyeMinutes = state.settings.initialCustomEyeMinutes
            waterMinutes = state.settings.initialCustomWaterMinutes
            focusMinutes = state.settings.initialCustomFocusMinutes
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
}
