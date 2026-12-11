import Carbon
import Name7Core

/// The mapped Caps Lock key (F18) as a system hot key while name7 is selected (no permission). macOS hands
/// a hot key to its owner before any app sees the key, so terminals that turn a key an input method left
/// without text into their own escape sequence (Ghostty-based ones) never get it, and the hot key reports
/// the release too, which input method key events never do.
@MainActor
final class CapsLockHotKey {
    private var hotKey: EventHotKeyRef?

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
        guard hotKey == nil else { return }
        let id = EventHotKeyID(signature: OSType(0x6E37_636B), id: 1)
        let status = RegisterEventHotKey(UInt32(CapsLockKeyMapping.f18KeyCode), 0, id, GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            Log.capsLock.error("RegisterEventHotKey(F18) failed: \(status, privacy: .public)")
        }
    }

    func unregister() {
        guard let hotKey else { return }
        UnregisterEventHotKey(hotKey)
        self.hotKey = nil
    }
}
