import CoreGraphics

public enum SyntheticEvent: Equatable, Sendable {
    case mouse(down: Bool, button: MouseButton, location: CGPoint?, clickState: Int64)
    case key(down: Bool, keyCode: CGKeyCode, flags: CGEventFlags)
}

public protocol EventPosting: Sendable {
    var cursorLocation: CGPoint? { get }
    func post(_ event: SyntheticEvent)
}

private final class EventSourceBox: @unchecked Sendable {
    let source: CGEventSource?

    init(_ source: CGEventSource?) {
        self.source = source
    }
}

public struct CGEventPoster: EventPosting {
    private let sourceBox: EventSourceBox

    internal var eventSource: CGEventSource? {
        sourceBox.source
    }

    public var hasEventSource: Bool {
        sourceBox.source != nil
    }

    public init(eventSource: CGEventSource? = CGEventSource(stateID: .hidSystemState)) {
        self.sourceBox = EventSourceBox(eventSource)
    }

    public var cursorLocation: CGPoint? {
        CGEvent(source: sourceBox.source)?.location
    }

    public func post(_ event: SyntheticEvent) {
        switch event {
        case let .mouse(down, button, location, clickState):
            postMouse(down: down, button: button, location: location, clickState: clickState)
        case let .key(down, keyCode, flags):
            postKey(down: down, keyCode: keyCode, flags: flags)
        }
    }

    private func postMouse(down: Bool, button: MouseButton, location: CGPoint?, clickState: Int64) {
        if let location {
            CGWarpMouseCursorPosition(location)
            CGAssociateMouseAndMouseCursorPosition(1)
        }
        let point = location ?? cursorLocation ?? .zero
        let (type, cgButton) = Self.mapping(button: button, down: down)
        guard let event = CGEvent(
            mouseEventSource: sourceBox.source,
            mouseType: type,
            mouseCursorPosition: point,
            mouseButton: cgButton
        ) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        event.post(tap: .cghidEventTap)
    }

    private func postKey(down: Bool, keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: sourceBox.source, virtualKey: keyCode, keyDown: down) else { return }
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    private static func mapping(button: MouseButton, down: Bool) -> (CGEventType, CGMouseButton) {
        switch button {
        case .left: return (down ? .leftMouseDown : .leftMouseUp, .left)
        case .right: return (down ? .rightMouseDown : .rightMouseUp, .right)
        case .middle: return (down ? .otherMouseDown : .otherMouseUp, .center)
        }
    }
}
