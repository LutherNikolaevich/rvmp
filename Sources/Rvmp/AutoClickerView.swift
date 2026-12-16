import AutoClickerCore
import RvmpCore
import SwiftUI

struct AutoClickerSection: View {
    @Bindable var controller: AutoClickerController
    @State private var isExpanded: Bool
    @State private var isHovered = false

    init(controller: AutoClickerController, initiallyExpanded: Bool) {
        self.controller = controller
        _isExpanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: AppSymbol.autoClicker)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(controller.isRunning ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 18)

                Text("Auto clicker")
                    .font(.system(size: 13, weight: controller.isRunning ? .medium : .regular))
                    .foregroundStyle(controller.isRunning ? .primary : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if !controller.isAccessibilityTrusted {
                    HStack(spacing: 4) {
                        Button("Grant") {
                            controller.permissions.requestAccess()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tint)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Grant Accessibility permission for Auto clicker")
                        .accessibilityLabel("Grant Accessibility permission")

                        expandButton
                    }
                } else {
                    if controller.isRunning {
                        Text("\(controller.actionCount)")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }

                    HStack(spacing: 2) {
                        expandButton

                        Button {
                            controller.toggle()
                        } label: {
                            Image(systemName: controller.isRunning ? AppSymbol.stop : AppSymbol.play)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                                .foregroundStyle(controller.isRunning ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        }
                        .help(controller.isRunning ? "Stop (F6 / Esc)" : "Start (F6)")
                        .accessibilityLabel(controller.isRunning ? "Stop Auto clicker" : "Start Auto clicker")
                        .disabled(!controller.isRunning && !controller.canStart)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.06 : 0))
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onHover { isHovered = $0 }
            .help(controller.isRunning ? "Running · \(controller.actionCount) actions" : controller.summary)
            .padding(.horizontal, 6)

            if isExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Mode", selection: $controller.mode) {
                        ForEach(AutoClickerController.Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if controller.mode == .mouse {
                        mouseControls
                    } else {
                        keyboardControls
                    }

                    timingControls

                    Text("F6 toggle · Esc or top-left stops")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .disabled(controller.isRunning)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 6)
            }
        }
        .onAppear {
            controller.permissions.refresh()
        }
        .onDisappear {
            controller.cancelRecordingKey()
        }
    }

    private var expandButton: some View {
        Button {
            isExpanded.toggle()
        } label: {
            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .controlSize(.small)
        .help(isExpanded ? "Hide options" : "Configure Auto clicker")
        .accessibilityLabel("Configure Auto clicker")
    }

    @ViewBuilder
    private var mouseControls: some View {
        HStack(spacing: 8) {
            Picker("Button", selection: $controller.button) {
                Text("Left").tag(MouseButton.left)
                Text("Right").tag(MouseButton.right)
                Text("Middle").tag(MouseButton.middle)
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)

            Picker("Click", selection: $controller.clickType) {
                Text("Single").tag(ClickType.single)
                Text("Double").tag(ClickType.double)
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
        .controlSize(.small)

        Picker("Position", selection: $controller.usesFixedPosition) {
            Text("Cursor").tag(false)
            Text("Fixed").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: .infinity)

        if controller.usesFixedPosition {
            HStack(spacing: 8) {
                Button {
                    controller.pickLocation()
                } label: {
                    if let countdown = controller.pickCountdown {
                        Text("Picking in \(countdown)s…")
                    } else {
                        Label("Pick (3s)", systemImage: AppSymbol.pickLocation)
                    }
                }
                .controlSize(.small)
                .disabled(controller.pickCountdown != nil)

                Spacer(minLength: 0)

                if let point = controller.fixedPoint {
                    Text("(\(Int(point.x)), \(Int(point.y)))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text("No point set")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var keyboardControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(controller.keyDisplayName)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.secondary.opacity(0.14))
                    )

                Button(controller.isRecordingKey ? "Press a key…" : "Record key") {
                    if controller.isRecordingKey {
                        controller.cancelRecordingKey()
                    } else {
                        controller.startRecordingKey()
                    }
                }
                .controlSize(.small)

                Spacer(minLength: 0)
            }

            if let hint = controller.recordingHint {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 6) {
                modifierToggle("⌘", isOn: $controller.useCommand)
                modifierToggle("⌥", isOn: $controller.useOption)
                modifierToggle("⌃", isOn: $controller.useControl)
                modifierToggle("⇧", isOn: $controller.useShift)
                Spacer(minLength: 0)
            }
        }
    }

    private func modifierToggle(_ symbol: String, isOn: Binding<Bool>) -> some View {
        Toggle(symbol, isOn: isOn)
            .toggleStyle(.button)
            .controlSize(.small)
            .font(.system(size: 11, weight: .medium))
    }

    @ViewBuilder
    private var timingControls: some View {
        let interval = modeBinding(mouse: \.mouseIntervalMs, key: \.keyIntervalMs)
        let repeatsForever = modeBinding(mouse: \.mouseRepeatsForever, key: \.keyRepeatsForever)
        let repeatCount = modeBinding(mouse: \.mouseRepeatCount, key: \.keyRepeatCount)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Interval")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .leading)
                TextField("", value: interval, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 58)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 11))
                    .monospacedDigit()
                Stepper("", value: interval, in: 10...60000, step: 10)
                    .labelsHidden()
                    .controlSize(.small)
                Text("ms")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Text("Delay")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .leading)
                Stepper("\(controller.startDelaySeconds) s", value: $controller.startDelaySeconds, in: 0...60)
                    .font(.system(size: 11))
                    .controlSize(.small)
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Toggle("Until stopped", isOn: repeatsForever)
                    .font(.system(size: 11))
                    .controlSize(.small)
                Spacer(minLength: 0)
                if !repeatsForever.wrappedValue {
                    TextField("", value: repeatCount, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 56)
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 11))
                        .monospacedDigit()
                    Stepper("", value: repeatCount, in: 1...100000)
                        .labelsHidden()
                        .controlSize(.small)
                    Text("times")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func modeBinding<Value>(
        mouse: ReferenceWritableKeyPath<AutoClickerController, Value>,
        key: ReferenceWritableKeyPath<AutoClickerController, Value>
    ) -> Binding<Value> {
        Binding(
            get: { controller[keyPath: controller.mode == .mouse ? mouse : key] },
            set: { controller[keyPath: controller.mode == .mouse ? mouse : key] = $0 }
        )
    }
}
