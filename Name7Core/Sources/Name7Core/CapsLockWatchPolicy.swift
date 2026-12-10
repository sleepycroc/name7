/// Decides when the IME's lock watcher turns the system Caps Lock lock off.
///
/// macOS bypasses input methods while secure event input is on (password fields), so a Caps Lock
/// tap there never reaches the IME and the lock it turns on uppercases the field. The watcher clears
/// that lock, but only while name7 is the user's input source: with another source selected, Caps
/// Lock keeps its usual meaning. Under secure input the current keyboard source can be a forced
/// ASCII layout instead of name7, so a source seen while secure input is on never overrides the
/// selection seen outside it, unless it is name7 itself.
public struct CapsLockWatchPolicy: Sendable {
    private var name7Selected = false

    public init() {}

    /// Records the current keyboard input source (on start and on every selection change).
    public mutating func observeSource(name7IsCurrent: Bool, secureInput: Bool) {
        guard !secureInput || name7IsCurrent else { return }
        name7Selected = name7IsCurrent
    }

    /// Whether the watcher should turn the system lock off, given the state it just read.
    public mutating func shouldRelease(lockOn: Bool, name7IsCurrent: Bool, secureInput: Bool) -> Bool {
        observeSource(name7IsCurrent: name7IsCurrent, secureInput: secureInput)
        return lockOn && name7Selected
    }
}
