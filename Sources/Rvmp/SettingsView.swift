import SwiftUI

struct SettingsView: View {
    let state: AppState

    @AppStorage(AppSettings.Key.eyeEnabled) private var eyeEnabled = true
    @AppStorage(AppSettings.Key.eyeMinutes) private var eyeMinutes = 20.0
    @AppStorage(AppSettings.Key.eyeOverlayEnabled) private var eyeOverlayEnabled = false

    @AppStorage(AppSettings.Key.waterEnabled) private var waterEnabled = true
    @AppStorage(AppSettings.Key.waterMinutes) private var waterMinutes = 45.0

    @AppStorage(AppSettings.Key.pomodoroEnabled) private var pomodoroEnabled = true
    @AppStorage(AppSettings.Key.focusMinutes) private var focusMinutes = 25.0
    @AppStorage(AppSettings.Key.shortBreakMinutes) private var shortBreakMinutes = 5.0
    @AppStorage(AppSettings.Key.longBreakMinutes) private var longBreakMinutes = 15.0
    @AppStorage(AppSettings.Key.longBreakEvery) private var longBreakEvery = 4
    @AppStorage(AppSettings.Key.autoStartNextPhase) private var autoStartNextPhase = false

    @AppStorage(AppSettings.Key.notificationSound) private var notificationSound = true
    @AppStorage(AppSettings.Key.showCountdown) private var showCountdown = true

    @State private var showCustomStart = false

    var body: some View {
        Form {
            Section("Eye break") {
                Toggle("Enabled", isOn: $eyeEnabled)
                Stepper(
                    "Remind every \(Int(eyeMinutes)) min",
                    value: $eyeMinutes,
                    in: 1...120
                )
                .disabled(!eyeEnabled)
                .help("1-120 min")
                Toggle("Full-screen break overlay", isOn: $eyeOverlayEnabled)
                    .disabled(!eyeEnabled)
            }

            Section("Water") {
                Toggle("Enabled", isOn: $waterEnabled)
                Picker("Remind every", selection: waterPreset) {
                    Text("30 min").tag(30.0)
                    Text("45 min").tag(45.0)
                    Text("60 min").tag(60.0)
                    Text("Custom").tag(0.0)
                }
                .disabled(!waterEnabled)

                if !AppSettings.waterPresets.contains(waterMinutes) {
                    Stepper(
                        "Custom interval: \(Int(waterMinutes)) min",
                        value: $waterMinutes,
                        in: 5...240
                    )
                    .disabled(!waterEnabled)
                    .help("5-240 min")
                }
            }

            Section("Pomodoro") {
                Toggle("Enabled", isOn: $pomodoroEnabled)
                Stepper(
                    "Focus: \(Int(focusMinutes)) min",
                    value: $focusMinutes,
                    in: 1...120
                )
                .help("1-120 min")
                Stepper(
                    "Short break: \(Int(shortBreakMinutes)) min",
                    value: $shortBreakMinutes,
                    in: 1...60
                )
                .help("1-60 min")
                Stepper(
                    "Long break: \(Int(longBreakMinutes)) min",
                    value: $longBreakMinutes,
                    in: 1...120
                )
                .help("1-120 min")
                Stepper(
                    "Long break every \(longBreakEvery) focus sessions",
                    value: $longBreakEvery,
                    in: 2...12
                )
                Toggle("Auto-start next phase", isOn: $autoStartNextPhase)
            }

            Section("General") {
                Toggle("Notification sound", isOn: $notificationSound)
                Toggle("Show countdown in menu bar", isOn: $showCountdown)
                Toggle(
                    "Launch at login",
                    isOn: Binding(
                        get: { state.launchAtLoginEnabled },
                        set: { state.setLaunchAtLogin($0) }
                    )
                )
                if let note = state.launchAtLoginNote {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let error = state.launchAtLoginError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Session") {
                Button("Start all with custom durations…") {
                    showCustomStart = true
                }
                Text("Applies to this run only. Your saved intervals are not changed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 430, height: 660)
        .sheet(isPresented: $showCustomStart) {
            CustomStartSheet(state: state)
        }
        .onAppear {
            state.refreshLaunchAtLogin()
        }
        .onChange(of: AppSettings()) { _, _ in
            state.reloadSettings()
        }
    }

    private var waterPreset: Binding<Double> {
        Binding(
            get: {
                AppSettings.waterPresets.contains(waterMinutes) ? waterMinutes : 0
            },
            set: { value in
                if value == 0 {
                    if AppSettings.waterPresets.contains(waterMinutes) {
                        waterMinutes = 50
                    }
                } else {
                    waterMinutes = value
                }
            }
        )
    }
}

struct CustomStartSheet: View {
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
