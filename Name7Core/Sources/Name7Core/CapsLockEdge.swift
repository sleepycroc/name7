/// Which edge of the physical Caps Lock key a `flagsChanged` event belongs to.
///
/// One physical tap can arrive as two keyCode-57 events, one on press and one around the release,
/// and the lock flag they carry depends on when the IME reset the system lock, so the lock flag
/// cannot tell them apart. The key state read at handling time can: only the press edge is a tap.
/// That state follows the Caps Lock lock rather than the physical key (it reads up 2-15 ms after a
/// lock reset while the key is still held), so nothing may turn the lock off before the press is handled.
/// The IME's own lock reset arrives with keyCode 255 and is never a Caps Lock edge.
public enum CapsLockEdge: Equatable, Sendable {
    case press
    case release
    /// Not the Caps Lock key (other modifiers, the lock reset with keyCode 255).
    case none

    public static let capsLockKeyCode: UInt16 = 57

    /// `keyIsDown` is `CGEventSource.keyState(.hidSystemState, key: 57)` read when the event is handled.
    public init(keyCode: UInt16, keyIsDown: Bool) {
        guard keyCode == Self.capsLockKeyCode else {
            self = .none
            return
        }
        self = keyIsDown ? .press : .release
    }
}
