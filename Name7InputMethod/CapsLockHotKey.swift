import Carbon
import Name7Core

/// The mapped Caps Lock key (F18) as a system hot key while name7 is selected (no permission). macOS hands
/// a hot key to its owner before any app sees the key, so terminals that turn a key an input method left
/// without text into their own escape sequence (Ghostty-based ones) never get it, and the hot key reports
/// the release too, which input method key events never do. One hot key per modifier combination, so
/// the key still switches while Shift, Control, Option or Command is held.
@MainActor
final class CapsLockHotKey {
    private static let modifierCombinations: [UInt32] = (0..<16).map { bits in
        [cmdKey, shiftKey, optionKey, controlKey].enumerated()
            .filter { bits & (1 << $0.offset) != 0 }
            .reduce(0) { $0 | UInt32($1.element) }
    }

    private var hotKeys: [EventHotKeyRef] = []

    init() {
        var types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let time = GetEventTime(event)
            MainActor.assumeIsolated { InputRuntime.shared.capsLockKey(pressed: pressed, at: time) }
            return noErr
        }, types.count, &types, nil, nil)
        if status != noErr {
            Log.capsLock.error("InstallEventHandler(hot key) failed: \(status, privacy: .public)")
        }
    }

    func register() {
        guard hotKeys.isEmpty else { return }
        let id = EventHotKeyID(signature: OSType(0x6E37_636B), id: 1)
        for modifiers in Self.modifierCombinations {
            var hotKey: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(CapsLockKeyMapping.f18KeyCode), modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
            if let hotKey {
                hotKeys.append(hotKey)
            } else {
                Log.capsLock.error("RegisterEventHotKey(F18, \(modifiers, privacy: .public)) failed: \(status, privacy: .public)")
            }
        }
    }

    func unregister() {
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        hotKeys = []
    }
}
