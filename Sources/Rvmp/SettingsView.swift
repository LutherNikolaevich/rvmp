import RvmpCore
import SwiftUI

struct SettingsView: View {
    let state: AppState

    @AppStorage(AppSettings.Key.eyeEnabled) private var eyeEnabled = AppSettings.Default.eyeEnabled
    @AppStorage(AppSettings.Key.eyeMinutes) private var eyeMinutes = AppSettings.Default.eyeMinutes
    @AppStorage(AppSettings.Key.eyeOverlayEnabled) private var eyeOverlayEnabled = AppSettings.Default.eyeOverlayEnabled

    @AppStorage(AppSettings.Key.waterEnabled) private var waterEnabled = AppSettings.Default.waterEnabled
    @AppStorage(AppSettings.Key.waterMinutes) private var waterMinutes = AppSettings.Default.waterMinutes

    @AppStorage(AppSettings.Key.pomodoroEnabled) private var pomodoroEnabled = AppSettings.Default.pomodoroEnabled
    @AppStorage(AppSettings.Key.focusMinutes) private var focusMinutes = AppSettings.Default.focusMinutes
    @AppStorage(AppSettings.Key.shortBreakMinutes) private var shortBreakMinutes = AppSettings.Default.shortBreakMinutes
    @AppStorage(AppSettings.Key.longBreakMinutes) private var longBreakMinutes = AppSettings.Default.longBreakMinutes
    @AppStorage(AppSettings.Key.longBreakEvery) private var longBreakEvery = AppSettings.Default.longBreakEvery
    @AppStorage(AppSettings.Key.autoStartNextPhase) private var autoStartNextPhase = AppSettings.Default.autoStartNextPhase

    @AppStorage(AppSettings.Key.autoClickerEnabled) private var autoClickerEnabled = AppSettings.Default.autoClickerEnabled

    @AppStorage(AppSettings.Key.notificationSound) private var notificationSound = AppSettings.Default.notificationSound
    @AppStorage(AppSettings.Key.showCountdown) private var showCountdown = AppSettings.Default.showCountdown
    @AppStorage(AppSettings.Key.menuBarDisplayMode) private var menuBarDisplayMode = AppSettings.Default.menuBarDisplayMode

    var body: some View {
        Form {
            Section("Modules") {
                Toggle("Eye break", isOn: $eyeEnabled)
                Toggle("Water", isOn: $waterEnabled)
                Toggle("Pomodoro", isOn: $pomodoroEnabled)
                Toggle("Auto clicker", isOn: $autoClickerEnabled)
                Button("Run Setup Assistant…") {
                    state.showOnboarding()
                }
            }

            if eyeEnabled {
                Section("Eye break") {
                    Stepper(
                        "Remind every \(Int(eyeMinutes)) min",
                        value: $eyeMinutes,
                        in: 1...120
                    )
                    Toggle("Full-screen break overlay", isOn: $eyeOverlayEnabled)
                }
            }

            if waterEnabled {
                Section("Water") {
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

                    if !AppSettings.waterPresets.contains(waterMinutes) {
                        Stepper(
                            "Custom interval: \(Int(waterMinutes)) min",
                            value: $waterMinutes,
                            in: 5...240
                        )
                    }
                }
            }

            if pomodoroEnabled {
                Section("Pomodoro") {
                    Stepper(
                        "Focus: \(Int(focusMinutes)) min",
                        value: $focusMinutes,
                        in: 1...120
                    )
                    Stepper(
                        "Short break: \(Int(shortBreakMinutes)) min",
                        value: $shortBreakMinutes,
                        in: 1...60
                    )
                    Stepper(
                        "Long break: \(Int(longBreakMinutes)) min",
                        value: $longBreakMinutes,
                        in: 1...120
                    )
                    Stepper(
                        "Long break every \(longBreakEvery) focus sessions",
                        value: $longBreakEvery,
                        in: 2...12
                    )
                    Toggle("Auto-start next phase", isOn: $autoStartNextPhase)
                }
            }

            if autoClickerEnabled {
                Section("Auto clicker") {
                    HStack {
                        Text("Accessibility permission")
                        Spacer()
                        Text(state.autoClicker.isAccessibilityTrusted ? "Granted" : "Required")
                            .foregroundStyle(state.autoClicker.isAccessibilityTrusted ? .green : .orange)
                    }
                    if !state.autoClicker.isAccessibilityTrusted {
                        Button("Open Accessibility Settings…") {
                            state.autoClicker.permissions.requestAccess()
                        }
                    }
                    Stepper(
                        "Start delay: \(state.autoClicker.startDelaySeconds) s",
                        value: Binding(
                            get: { state.autoClicker.startDelaySeconds },
                            set: { state.autoClicker.startDelaySeconds = $0 }
                        ),
                        in: 0...60
                    )
                    Text("Global toggle: F6. Emergency stop: Esc or move pointer to top-left corner.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("General") {
                if state.anyEnabled {
                    Toggle("Notification sound", isOn: $notificationSound)
                }
                Toggle("Show countdown in menu bar", isOn: $showCountdown)
                if state.enabledHabits.count > 1 {
                    Picker("Menu bar timer", selection: $menuBarDisplayMode) {
                        Text("Next due").tag(MenuBarDisplayMode.nextDue.rawValue)
                        if eyeEnabled {
                            Text("Eye break").tag(MenuBarDisplayMode.eye.rawValue)
                        }
                        if waterEnabled {
                            Text("Water").tag(MenuBarDisplayMode.water.rawValue)
                        }
                        if pomodoroEnabled {
                            Text("Pomodoro").tag(MenuBarDisplayMode.pomodoro.rawValue)
                        }
                    }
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
        .frame(width: 430)
        .frame(minHeight: 360, maxHeight: 680)
        .onAppear {
            state.refreshLaunchAtLogin()
            state.autoClicker.permissions.refresh()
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
