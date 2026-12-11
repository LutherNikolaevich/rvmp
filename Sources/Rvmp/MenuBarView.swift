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
    let state: AppState

    var body: some View {
        HStack(spacing: 4) {
            if let habit = state.nextDueHabit {
                Image(systemName: state.symbol(for: habit))
                if state.settings.showCountdown {
                    Text(CountdownFormatter.string(from: state.timerState(habit).remaining))
                        .monospacedDigit()
                }
            } else {
                Image(systemName: AppSymbol.idle)
            }
        }
    }
}

struct MenuBarView: View {
    let state: AppState

    @Environment(\.openSettings) private var openSettings
    @State private var showCustomStart = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Habit.allCases, id: \.self) { habit in
                HabitRow(state: state, habit: habit)
                if habit != Habit.allCases.last {
                    Divider()
                        .padding(.leading, 44)
                }
            }

            Divider()

            HStack(spacing: 8) {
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
                .disabled(!state.anyEnabled)

                if !state.anyRunning && state.hasPartiallyElapsedTimers {
                    Button {
                        state.resetAll()
                    } label: {
                        Image(systemName: AppSymbol.reset)
                    }
                    .help("Reset all timers")
                    .accessibilityLabel("Reset all timers")
                }

                Button {
                    showCustomStart = true
                } label: {
                    Label("Custom…", systemImage: AppSymbol.custom)
                }
                .help("Start all with custom durations")

                Spacer(minLength: 0)

                Button {
                    state.snoozeAll()
                } label: {
                    Label("Snooze 10m", systemImage: AppSymbol.snooze)
                }

                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: {
                    Image(systemName: AppSymbol.settings)
                }
                .keyboardShortcut(",", modifiers: .command)
                .help("Settings (⌘,)")
                .accessibilityLabel("Settings")

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: AppSymbol.quit)
                }
                .keyboardShortcut("q", modifiers: .command)
                .help("Quit (⌘Q)")
                .accessibilityLabel("Quit")
            }
            .font(.system(size: 12))
            .buttonStyle(.borderless)
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 368)
        .padding(.vertical, 4)
        .sheet(isPresented: $showCustomStart) {
            CustomStartSheet(state: state)
        }
    }
}

private struct HabitRow: View {
    let state: AppState
    let habit: Habit

    private var timer: TimerState {
        state.timerState(habit)
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbol(for: habit))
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

                Text(state.subtitle(for: habit))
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
                    Image(systemName: timer.isRunning ? AppSymbol.pause : AppSymbol.play)
                }
                .help(timer.isRunning ? "Pause" : "Start")
                .accessibilityLabel("\(timer.isRunning ? "Pause" : "Start") \(state.title(for: habit))")
                .accessibilityValue(timer.enabled ? CountdownFormatter.string(from: timer.remaining) : "Disabled")
                .disabled(!timer.enabled)

                Button {
                    state.skip(habit)
                } label: {
                    Image(systemName: AppSymbol.skip)
                }
                .help("Skip")
                .accessibilityLabel("Skip \(state.title(for: habit))")
                .disabled(!timer.enabled)

                if habit == .eye {
                    Button {
                        state.breakNow()
                    } label: {
                        Image(systemName: AppSymbol.breakNow)
                    }
                    .help("Break now")
                    .accessibilityLabel("Take eye break now")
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
