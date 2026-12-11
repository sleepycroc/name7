import AppKit
import InputMethodKit
import Name7Core

/// InputMethodKit calls every override on the main thread but declares them nonisolated,
/// so each one enters the main actor through `MainActor.assumeIsolated`; the controller's own
/// state is main-actor isolated, which is what makes the unchecked Sendable conformance hold.
/// The client calls `deactivateServer` from inside our own `insertText`; that call is not a focus
/// change, so it must not commit the composition that is being applied.
@MainActor
@objc(Name7InputController)
final class Name7InputController: IMKInputController, @unchecked Sendable {
    private lazy var engine = KeyEngine(state: InputRuntime.shared.state)
    private var hasMarkedText = false
    private var isApplying = false
    private(set) var activeClient: IMKTextInput?

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask([.keyDown, .keyUp, .flagsChanged, .leftMouseDown]).rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        let type = event.type
        let timestamp = event.timestamp
        let keyCode = event.keyCode
        let flags = event.modifierFlags
        let characters = type == .keyDown ? event.characters ?? "" : ""
        let isRepeat = type == .keyDown && event.isARepeat
        nonisolated(unsafe) let client = sender as? IMKTextInput
        return MainActor.assumeIsolated {
            handle(type, timestamp: timestamp, keyCode: keyCode, flags: flags, characters: characters, isRepeat: isRepeat, client: client)
        }
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        nonisolated(unsafe) let client = sender as? IMKTextInput
        MainActor.assumeIsolated {
            activeClient = client
            InputRuntime.shared.activate(self)
        }
    }

    override func deactivateServer(_ sender: Any!) {
        nonisolated(unsafe) let client = sender as? IMKTextInput
        MainActor.assumeIsolated {
            guard !isApplying else { return }
            apply(.commit, to: client)
            activeClient = nil
            InputRuntime.shared.deactivate(self)
        }
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        nonisolated(unsafe) let client = sender as? IMKTextInput
        MainActor.assumeIsolated {
            guard !isApplying else { return }
            apply(.commit, to: client)
        }
    }

    private func handle(
        _ type: NSEvent.EventType, timestamp: TimeInterval, keyCode: UInt16, flags: NSEvent.ModifierFlags, characters: String,
        isRepeat: Bool, client: IMKTextInput?
    ) -> Bool {
        switch type {
        case .keyDown where keyCode == CapsLockKeyMapping.f18KeyCode:
            // The mapped Caps Lock key: the press switches at once and its key repeats are swallowed.
            if !isRepeat {
                LongPressMonitor.capsLockKey(pressed: true, at: timestamp)
                apply(.capsLockTap, to: client)
            }
            return true
        case .keyUp where keyCode == CapsLockKeyMapping.f18KeyCode:
            LongPressMonitor.capsLockKey(pressed: false, at: timestamp)
            return true
        case .keyDown:
            return apply(.key(keyCode: keyCode, characters: characters, modifiers: KeyModifiers(flags)), to: client)
        case .keyUp:
            return false
        case .flagsChanged where keyCode == Self.capsLockKeyCode:
            InputRuntime.shared.unmappedCapsLockKeyPressed()
            return true
        case .leftMouseDown:
            apply(.commit, to: client)
            return false
        case .flagsChanged:
            // Shift and the other modifiers must reach the app untouched; they never reach the engine.
            InputRuntime.shared.syncSystemCapsLock()
            return false
        default:
            return false
        }
    }

    private static let capsLockKeyCode: UInt16 = 57

    @discardableResult
    func apply(_ event: EngineEvent, to client: IMKTextInput?) -> Bool {
        isApplying = true
        defer { isApplying = false }
        let output = engine.handle(event)
        let replacement = NSRange(location: NSNotFound, length: NSNotFound)
        if !output.insert.isEmpty {
            client?.insertText(output.insert, replacementRange: replacement)
            hasMarkedText = false
        }
        if let marked = output.marked {
            let text = NSAttributedString(string: marked, attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue])
            client?.setMarkedText(text, selectionRange: NSRange(location: text.length, length: 0), replacementRange: replacement)
            hasMarkedText = true
        } else if hasMarkedText {
            client?.setMarkedText("", selectionRange: NSRange(location: 0, length: 0), replacementRange: replacement)
            hasMarkedText = false
        }
        return !output.passThrough
    }
}

private extension KeyModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self = []
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.capsLock) { insert(.capsLock) }
    }
}
