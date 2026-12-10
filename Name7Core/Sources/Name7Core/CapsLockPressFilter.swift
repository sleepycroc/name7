import Foundation

/// One keyCode-57 `flagsChanged` event as the system stamped it, so a second delivery of the same
/// event can be told apart from a new press.
public struct CapsLockEvent: Equatable, Sendable {
    /// `NSEvent.timestamp`: seconds since boot when the event happened, not when it was handled.
    public var timestamp: TimeInterval
    public var keyCode: UInt16
    /// `NSEvent.modifierFlags.rawValue`.
    public var flags: UInt

    public init(timestamp: TimeInterval, keyCode: UInt16, flags: UInt) {
        self.timestamp = timestamp
        self.keyCode = keyCode
        self.flags = flags
    }
}

/// Counts one Caps Lock press once even when an app hands the IME the same event more than once.
///
/// VS Code (Electron) delivers every Caps Lock event twice, 10-20 ms apart, through the same or a
/// second input context, so the filter must live in the per-process runtime, not in a controller.
/// Duplicates are recognized by the event's own identity rather than by a time window, because
/// real taps can come as close together as 31 ms.
public struct CapsLockPressFilter: Sendable {
    private var lastPress: CapsLockEvent?

    public init() {}

    /// Whether `event`, classified as `edge`, is a press that has not been counted yet.
    /// Releases and other keys never count and do not forget the last counted press.
    public mutating func isNewTap(_ edge: CapsLockEdge, _ event: CapsLockEvent) -> Bool {
        guard edge == .press, event != lastPress else { return false }
        lastPress = event
        return true
    }
}
