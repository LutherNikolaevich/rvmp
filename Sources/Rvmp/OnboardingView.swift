import AppKit
import RvmpCore
import SwiftUI

@MainActor
final class OnboardingWindowController {
    private var window: NSWindow?

    func show(state: AppState) {
        let target: NSWindow
        if let window {
            target = window
        } else {
            let newWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 440, height: 470),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            newWindow.title = "Welcome to Rvmp"
            newWindow.isReleasedWhenClosed = false
            newWindow.center()
            self.window = newWindow
            target = newWindow
        }

        target.contentView = NSHostingView(rootView: OnboardingView(state: state))
        target.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
        window = nil
    }
}

struct OnboardingView: View {
    let state: AppState

    @State private var eyeEnabled: Bool
    @State private var waterEnabled: Bool
    @State private var pomodoroEnabled: Bool
    @State private var autoClickerEnabled: Bool

    init(state: AppState) {
        self.state = state
        _eyeEnabled = State(initialValue: state.settings.eyeEnabled)
        _waterEnabled = State(initialValue: state.settings.waterEnabled)
        _pomodoroEnabled = State(initialValue: state.settings.pomodoroEnabled)
        _autoClickerEnabled = State(initialValue: state.settings.autoClickerEnabled)
    }

    private var anySelected: Bool {
        eyeEnabled || waterEnabled || pomodoroEnabled || autoClickerEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: AppSymbol.onboarding)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Rvmp")
                        .font(.title3.weight(.semibold))
                    Text("Pick which modules to show in your menu bar. You can change these anytime in Settings.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 8) {
                moduleRow(
                    feature: .eye,
                    tint: .teal,
                    title: "Eye break",
                    description: "20-20-20 reminders with an optional full-screen break overlay.",
                    isOn: $eyeEnabled
                )
                moduleRow(
                    feature: .water,
                    tint: .blue,
                    title: "Water",
                    description: "Hydration reminders on a 30, 45, 60 min, or custom schedule.",
                    isOn: $waterEnabled
                )
                moduleRow(
                    feature: .pomodoro,
                    tint: .orange,
                    title: "Pomodoro",
                    description: "Focus, short break, and long break cycles with session tracking.",
                    isOn: $pomodoroEnabled
                )
                moduleRow(
                    feature: .autoClicker,
                    tint: .indigo,
                    title: "Auto clicker",
                    description: "Mouse and keyboard automation with F6 hotkey and fail-safes.",
                    isOn: $autoClickerEnabled
                )
            }

            if autoClickerEnabled {
                accessibilityNotice
            }

            Spacer(minLength: 0)

            HStack {
                if !anySelected {
                    Text("Select at least one module to continue.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button(state.needsOnboarding ? "Get Started" : "Save Modules") {
                    state.completeOnboarding(
                        eye: eyeEnabled,
                        water: waterEnabled,
                        pomodoro: pomodoroEnabled,
                        autoClicker: autoClickerEnabled
                    )
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!anySelected)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear {
            state.autoClicker.permissions.refresh()
        }
    }

    private func moduleRow(
        feature: AppFeature,
        tint: Color,
        title: String,
        description: String,
        isOn: Binding<Bool>
    ) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: AppSymbol.feature(feature))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isOn.wrappedValue ? tint : .secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(description)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Toggle("", isOn: isOn)
                    .labelsHidden()
                    .toggleStyle(.checkbox)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isOn.wrappedValue ? tint.opacity(0.08) : Color.secondary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isOn.wrappedValue ? tint.opacity(0.35) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var accessibilityNotice: some View {
        HStack(spacing: 8) {
            Image(systemName: AppSymbol.accessibility)
                .foregroundStyle(state.autoClicker.isAccessibilityTrusted ? .green : .orange)
            if state.autoClicker.isAccessibilityTrusted {
                Text("Accessibility permission granted.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                Text("Auto clicker needs Accessibility permission to send clicks/keys and use F6.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Grant…") {
                    state.autoClicker.permissions.requestAccess()
                }
                .controlSize(.small)
                Button {
                    state.autoClicker.permissions.refresh()
                } label: {
                    Image(systemName: AppSymbol.reset)
                }
                .buttonStyle(.borderless)
                .help("Refresh permission status")
                .accessibilityLabel("Refresh Accessibility status")
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.secondary.opacity(0.08))
        )
    }
}
