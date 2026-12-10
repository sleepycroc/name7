import Foundation

public enum CapsPress: Equatable, Sendable {
    case tap
    case longPress
}

/// Classifies one Caps Lock press from its press and release timestamps (seconds on one clock).
/// A press shorter than `threshold` is a tap; one held for at least `threshold` is a long press.
public struct CapsPressClassifier: Sendable {
    /// Gureum's value; see the long-press section of docs/architecture.md.
    public static let defaultThreshold: TimeInterval = 0.5

    public let threshold: TimeInterval
    private var pressedAt: TimeInterval?

    public init(threshold: TimeInterval = Self.defaultThreshold) {
        self.threshold = threshold
    }

    /// A press while one is already open restarts it, so a lost release never stretches the next press.
    public mutating func press(at time: TimeInterval) {
        pressedAt = time
    }

    /// Ends the open press; nil when no press is open (a duplicate or stray release).
    public mutating func release(at time: TimeInterval) -> CapsPress? {
        guard let pressedAt else { return nil }
        self.pressedAt = nil
        return time - pressedAt >= threshold ? .longPress : .tap
    }
}
