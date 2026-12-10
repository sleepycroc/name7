import Foundation

/// One keyCode-57 `flagsChanged` event as the IME received it.
public struct CapsLockEvent: Equatable, Sendable {
    /// `NSEvent.timestamp`: seconds since boot when the event happened, not when it was handled.
    public var timestamp: TimeInterval
    public var keyCode: UInt16
    /// `NSEvent.modifierFlags.rawValue`.
    public var flags: UInt
    /// The input context that delivered it: the controller instance and its client.
    public var origin: String

    public init(timestamp: TimeInterval, keyCode: UInt16, flags: UInt, origin: String) {
        self.timestamp = timestamp
        self.keyCode = keyCode
        self.flags = flags
        self.origin = origin
    }
}

/// Counts one Caps Lock press once even when an app hands the IME a copy of it.
///
/// VS Code (Electron) delivers every Caps Lock press twice, 12-30 ms apart with different
/// timestamps, through more than one input context, so the filter lives in the per-process
/// runtime. A press is a copy of the last counted press when it is the same event, or when it
/// comes through a different input context within `copyWindow` and no release came in between.
/// Presses through the same input context always count, so real taps 31 ms apart still toggle.
public struct CapsLockPressFilter: Sendable {
    /// Longer than the 12-30 ms copies measured in VS Code. A real second tap through another
    /// input context this soon would need a focus change between two taps.
    public static let copyWindow: TimeInterval = 0.1

    private var lastPress: CapsLockEvent?
    private var releasedSinceLastPress = true

    public init() {}

    /// Whether `event`, classified as `edge`, is a press that has not been counted yet.
    public mutating func isNewTap(_ edge: CapsLockEdge, _ event: CapsLockEvent) -> Bool {
        switch edge {
        case .none:
            return false
        case .release:
            releasedSinceLastPress = true
            return false
        case .press:
            if let lastPress, isCopy(event, of: lastPress) { return false }
            lastPress = event
            releasedSinceLastPress = false
            return true
        }
    }

    private func isCopy(_ event: CapsLockEvent, of press: CapsLockEvent) -> Bool {
        if event == press { return true }
        return event.origin != press.origin
            && !releasedSinceLastPress
            && abs(event.timestamp - press.timestamp) < Self.copyWindow
    }
}
