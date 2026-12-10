public struct KeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let shift = KeyModifiers(rawValue: 1 << 0)
    public static let control = KeyModifiers(rawValue: 1 << 1)
    public static let option = KeyModifiers(rawValue: 1 << 2)
    public static let command = KeyModifiers(rawValue: 1 << 3)
    /// The macOS Caps Lock flag; the engine ignores it because Caps Lock only switches modes.
    public static let capsLock = KeyModifiers(rawValue: 1 << 4)
}

public enum EngineEvent: Equatable, Sendable {
    case key(keyCode: UInt16, characters: String, modifiers: KeyModifiers)
    case capsLockTap
    case capsLockLongPress
    /// The user picked `mode` in the input menu.
    case selectMode(InputMode)
    /// Click, focus loss, app switch or deactivation.
    case commit
}

public struct EngineOutput: Equatable, Sendable {
    /// Text to commit to the client.
    public var insert: String
    /// The marked text to show; nil clears it.
    public var marked: String?
    /// True when the client should handle the original event.
    public var passThrough: Bool

    public init(insert: String = "", marked: String? = nil, passThrough: Bool = false) {
        self.insert = insert
        self.marked = marked
        self.passThrough = passThrough
    }
}

/// Turns every key, Caps Lock signal and commit request of one input controller into output.
/// Each controller owns one engine; all engines share one `SharedInputState`.
public struct KeyEngine {
    public let state: SharedInputState
    private var composer = HangulComposer()

    public init(state: SharedInputState) {
        self.state = state
    }

    public mutating func handle(_ event: EngineEvent) -> EngineOutput {
        switch event {
        case .capsLockTap:
            let committed = composer.flush()
            state.capsLockTap()
            return EngineOutput(insert: committed)
        case .capsLockLongPress:
            let committed = composer.flush()
            state.capsLockLongPress()
            return EngineOutput(insert: committed)
        case let .selectMode(mode):
            let committed = composer.flush()
            state.select(mode)
            return EngineOutput(insert: committed)
        case .commit:
            state.endCapsLockPress()
            return EngineOutput(insert: composer.flush())
        case let .key(keyCode, _, modifiers):
            state.endCapsLockPress()
            return handleKey(keyCode, modifiers)
        }
    }

    private mutating func handleKey(_ keyCode: UInt16, _ modifiers: KeyModifiers) -> EngineOutput {
        let shift = modifiers.contains(.shift)
        let plain = modifiers.isDisjoint(with: [.command, .control, .option])

        if plain, let letter = Self.letters[keyCode] {
            switch state.mode {
            case .korean:
                let step = composer.input(Dubeolsik.jamo(forKeyCode: keyCode, shift: shift)!)
                return EngineOutput(insert: step.committed, marked: marked)
            case .english:
                let uppercase = shift || state.uppercaseLock
                return EngineOutput(insert: composer.flush() + (uppercase ? letter.uppercased() : String(letter)))
            }
        }
        if plain, !shift, keyCode == Self.backquote, state.mode == .korean {
            return EngineOutput(insert: composer.flush() + "₩")
        }
        if plain, keyCode == Self.backspace, composer.backspace() {
            return EngineOutput(marked: marked)
        }
        return EngineOutput(insert: composer.flush(), passThrough: true)
    }

    private var marked: String? {
        composer.composing.isEmpty ? nil : composer.composing
    }

    private static let backquote: UInt16 = 50
    private static let backspace: UInt16 = 51

    /// ANSI QWERTY virtual key codes of the letter keys.
    private static let letters: [UInt16: Character] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v", 11: "b",
        12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t", 31: "o", 32: "u", 34: "i", 35: "p",
        37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
    ]
}
