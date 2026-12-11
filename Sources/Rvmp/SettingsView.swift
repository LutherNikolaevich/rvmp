import RvmpCore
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
    @AppStorage(AppSettings.Key.menuBarDisplayMode) private var menuBarDisplayMode = MenuBarDisplayMode.nextDue.rawValue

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
                Toggle("Full-screen break overlay", isOn: $eyeOverlayEnabled)
                    .disabled(!eyeEnabled)
            }

            Section("Water") {
                Toggle("Enabled", isOn: $waterEnabled)
                HStack {
                    Text("Remind every")
                    Spacer()
                    Picker("Remind every", selection: waterPreset) {
                        Text("30 min").tag(30.0)
                        Text("45 min").tag(45.0)
                        Text("60 min").tag(60.0)
                        Text("Custom").tag(0.0)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                }
                .disabled(!waterEnabled)

                if !AppSettings.waterPresets.contains(waterMinutes) {
                    Stepper(
                        "Custom interval: \(Int(waterMinutes)) min",
                        value: $waterMinutes,
                        in: 5...240
                    )
                    .disabled(!waterEnabled)
                }
            }

            Section("Pomodoro") {
                Toggle("Enabled", isOn: $pomodoroEnabled)
                Stepper(
                    "Focus: \(Int(focusMinutes)) min",
                    value: $focusMinutes,
                    in: 1...120
                )
                .disabled(!pomodoroEnabled)
                Stepper(
                    "Short break: \(Int(shortBreakMinutes)) min",
                    value: $shortBreakMinutes,
                    in: 1...60
                )
                .disabled(!pomodoroEnabled)
                Stepper(
                    "Long break: \(Int(longBreakMinutes)) min",
                    value: $longBreakMinutes,
                    in: 1...120
                )
                .disabled(!pomodoroEnabled)
                Stepper(
                    "Long break every \(longBreakEvery) focus sessions",
                    value: $longBreakEvery,
                    in: 2...12
                )
                .disabled(!pomodoroEnabled)
                Toggle("Auto-start next phase", isOn: $autoStartNextPhase)
                    .disabled(!pomodoroEnabled)
            }

            Section("General") {
                Toggle("Notification sound", isOn: $notificationSound)
                Toggle("Show countdown in menu bar", isOn: $showCountdown)
                Picker("Menu bar timer", selection: $menuBarDisplayMode) {
                    Text("Next due").tag(MenuBarDisplayMode.nextDue.rawValue)
                    Text("Eye break").tag(MenuBarDisplayMode.eye.rawValue)
                    Text("Water").tag(MenuBarDisplayMode.water.rawValue)
                    Text("Pomodoro").tag(MenuBarDisplayMode.pomodoro.rawValue)
                }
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
        }
        .formStyle(.grouped)
        .frame(width: 430, height: 630)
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
