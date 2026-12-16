import AppKit
import Carbon.HIToolbox

@MainActor
final class HotkeyManager {
    static let escapeKeyCode = UInt16(kVK_Escape)
    static let toggleKeyCode = UInt16(kVK_F6)
    private static let cornerTolerance: CGFloat = 2
    private static let cornerPollInterval: TimeInterval = 0.05
    private static let hotKeySignature: OSType = 0x41434C4B
    private static var toggleAction: (@MainActor () -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var monitors: [Any] = []
    private var cornerTimer: Timer?
    private var stopAction: @MainActor () -> Void = {}
    private(set) var isInstalled = false

    func install(onToggle: @escaping @MainActor () -> Void, onStop: @escaping @MainActor () -> Void) {
        if isInstalled {
            uninstall()
        }
        Self.toggleAction = onToggle
        stopAction = onStop
        installToggleHotKey()
        isInstalled = true
    }

    func uninstall() {
        setCornerFailsafeArmed(false)
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
            self.handlerRef = nil
        }
        Self.toggleAction = nil
        stopAction = {}
        isInstalled = false
    }

    func setCornerFailsafeArmed(_ armed: Bool) {
        cornerTimer?.invalidate()
        cornerTimer = nil
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
        monitors.removeAll()
        guard armed else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode else { return }
            MainActor.assumeIsolated { self?.stopAction() }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            if event.keyCode == Self.escapeKeyCode {
                MainActor.assumeIsolated { self?.stopAction() }
            }
            return event
        }) {
            monitors.append(local)
        }
        let timer = Timer(timeInterval: Self.cornerPollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if Self.isCursorInTopLeftCorner() {
                    self?.stopAction()
                }
            }
        }
        timer.tolerance = 0.015
        RunLoop.main.add(timer, forMode: .common)
        cornerTimer = timer
    }

    private func installToggleHotKey() {
        var pressedEvent = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            MainActor.assumeIsolated { HotkeyManager.toggleAction?() }
            return noErr
        }, 1, &pressedEvent, nil, &handlerRef)

        RegisterEventHotKey(
            UInt32(Self.toggleKeyCode),
            0,
            EventHotKeyID(signature: Self.hotKeySignature, id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private static func isCursorInTopLeftCorner() -> Bool {
        guard let frame = NSScreen.screens.first?.frame else { return false }
        let mouse = NSEvent.mouseLocation
        return mouse.x <= frame.minX + cornerTolerance && mouse.y >= frame.maxY - cornerTolerance
    }
}
