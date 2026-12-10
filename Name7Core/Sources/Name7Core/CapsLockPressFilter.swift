/// Counts one physical Caps Lock press once even when an app hands the IME a copy of it.
///
/// VS Code delivers every Caps Lock press twice through the same controller and client, 12-30 ms
/// apart with different timestamps, so neither the event nor its input context tells the copy apart,
/// and a time window would drop real taps that come 31 ms apart. The HID system's flagsChanged
/// counter (`CGEventSource.counterForEventType(.hidSystemState, eventType: .flagsChanged)`, no
/// permission) moves only on a real HID-level modifier change, never on an app's re-dispatch, so a
/// press edge that reads the same counter as the last counted tap is a copy.
public struct CapsLockPressFilter: Sendable {
    private var lastTapCounter: UInt32?

    public init() {}

    /// Whether a keyCode-57 event classified as `edge`, handled while the HID flagsChanged counter
    /// read `hidCounter`, is a new tap. Releases and other keys never count.
    public mutating func isNewTap(_ edge: CapsLockEdge, hidCounter: UInt32) -> Bool {
        guard edge == .press, hidCounter != lastTapCounter else { return false }
        lastTapCounter = hidCounter
        return true
    }
}
