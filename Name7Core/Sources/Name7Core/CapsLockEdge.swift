/// Which edge of the physical Caps Lock key a `flagsChanged` event belongs to.
///
/// One physical tap can arrive as two keyCode-57 events, one on press and one around the release,
/// and the lock flag they carry depends on when the IME reset the system lock, so the lock flag
/// cannot tell them apart. The key's own state at handling time can: only the press edge is a tap.
/// The IME's own lock reset arrives with keyCode 255 and is never a Caps Lock edge.
public enum CapsLockEdge: Equatable, Sendable {
    case press
    case release
    /// Not the Caps Lock key (other modifiers, the lock reset with keyCode 255).
    case none

    public static let capsLockKeyCode: UInt16 = 57

    /// `keyIsDown` is whether the physical Caps Lock key is held when the event is handled.
    public init(keyCode: UInt16, keyIsDown: Bool) {
        guard keyCode == Self.capsLockKeyCode else {
            self = .none
            return
        }
        self = keyIsDown ? .press : .release
    }
}
