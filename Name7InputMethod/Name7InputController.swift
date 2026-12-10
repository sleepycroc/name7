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
        Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged, .leftMouseDown]).rawValue)
    }

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        let type = event.type
        let timestamp = event.timestamp
        let keyCode = event.keyCode
        let flags = event.modifierFlags
        let characters = type == .keyDown ? event.characters ?? "" : ""
        let origin = EventOrigin(event)
        nonisolated(unsafe) let client = sender as? IMKTextInput
        return MainActor.assumeIsolated {
            handle(type, timestamp: timestamp, keyCode: keyCode, flags: flags, characters: characters, origin: origin, client: client)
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

    /// An empty menu makes the client deactivate the server after every keystroke, which ends the
    /// composition, so the shared menu is offered only once a feature has added an item to it.
    override func menu() -> NSMenu! {
        nonisolated(unsafe) var menu: NSMenu?
        MainActor.assumeIsolated {
            let shared = InputRuntime.shared.menu
            menu = shared.items.isEmpty ? nil : shared
        }
        return menu
    }

    private func handle(
        _ type: NSEvent.EventType, timestamp: TimeInterval, keyCode: UInt16, flags: NSEvent.ModifierFlags, characters: String,
        origin: EventOrigin, client: IMKTextInput?
    ) -> Bool {
        switch type {
        case .keyDown:
            Log.key.debug("key down code=\(keyCode, privacy: .public) t=\(timestamp, format: .fixed(precision: 6), privacy: .public)")
            return apply(.key(keyCode: keyCode, characters: characters, modifiers: KeyModifiers(flags)), to: client)
        case .flagsChanged where keyCode == CapsLockEdge.capsLockKeyCode:
            let source = "ctl=\(String(UInt(bitPattern: ObjectIdentifier(self).hashValue), radix: 16)) "
                + "cid=\(client?.uniqueClientIdentifierString() ?? "nil") client=\(client?.bundleIdentifier() ?? "nil") \(origin)"
            if InputRuntime.shared.capsLockKeyChanged(timestamp: timestamp, lockOn: flags.contains(.capsLock), source: source) {
                apply(.capsLockTap, to: client)
            }
            return true
        case .leftMouseDown:
            apply(.commit, to: client)
            return false
        case .flagsChanged:
            // Shift and the other modifiers must reach the app untouched; they never reach the engine.
            if keyCode == SystemCapsLock.resetKeyCode {
                InputRuntime.shared.capsLockResetSeen(timestamp: timestamp)
            }
            if flags.contains(.capsLock) {
                InputRuntime.shared.releaseSystemCapsLock()
            }
            return false
        default:
            return false
        }
    }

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

/// Where an event came from, for the capslock log: `NSEvent.eventNumber` is valid only for mouse events,
/// so the posting process and event source state come from the underlying CGEvent instead.
struct EventOrigin: CustomStringConvertible, Sendable {
    let windowNumber: Int
    let sourcePID: Int64?
    let sourceStateID: Int64?

    init(_ event: NSEvent) {
        windowNumber = event.windowNumber
        sourcePID = event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID)
        sourceStateID = event.cgEvent?.getIntegerValueField(.eventSourceStateID)
    }

    var description: String {
        "win=\(windowNumber) srcpid=\(sourcePID.map(String.init) ?? "nil") srcstate=\(sourceStateID.map(String.init) ?? "nil")"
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
