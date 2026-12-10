import Foundation

public enum CapsPress: Equatable, Sendable {
    case tap
    case longPress
}

/// Classifies one Caps Lock press from its press and release timestamps (seconds on one clock).
/// A press shorter than `threshold` is a tap; one held for at least `threshold` is a long press,
/// decided as soon as the hold reaches the threshold while the key is still down.
public struct CapsPressClassifier: Sendable {
    /// Gureum's value; see the long-press section of docs/architecture.md.
    public static let defaultThreshold: TimeInterval = 0.5

    public let threshold: TimeInterval
    private var pressedAt: TimeInterval?
    private var decided = false

    public init(threshold: TimeInterval = Self.defaultThreshold) {
        self.threshold = threshold
    }

    /// A press while one is already open restarts it, so a lost release never stretches the next press.
    public mutating func press(at time: TimeInterval) {
        pressedAt = time
        decided = false
    }

    /// Called once the press that began at `time` has been held for `threshold`: true when that press
    /// is still open and not decided yet, which makes it a long press now. A press that was released
    /// or replaced since, or one already decided, gives false.
    public mutating func reachedThreshold(ofPressAt time: TimeInterval) -> Bool {
        guard pressedAt == time, !decided else { return false }
        decided = true
        return true
    }

    /// Ends the open press; nil when no press is open (a duplicate or stray release) or when it was
    /// already decided as a long press while held.
    public mutating func release(at time: TimeInterval) -> CapsPress? {
        guard let pressedAt else { return nil }
        self.pressedAt = nil
        guard !decided else { return nil }
        return time - pressedAt >= threshold ? .longPress : .tap
    }
}
