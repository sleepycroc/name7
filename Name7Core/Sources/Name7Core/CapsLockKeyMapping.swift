/// The keyboard `UserKeyMapping` entry that turns the Caps Lock key into F18 while name7 is the selected
/// input source. macOS then never toggles the Caps Lock lock (or its light) for a switch, and the IME
/// gets an ordinary key press and release instead of the lock change it used to infer the tap from.
public enum CapsLockKeyMapping {
    /// One `UserKeyMapping` entry: HID usages (page 7 in the high bits) keyed by source and destination.
    public typealias Entry = [String: UInt64]

    public static let sourceKey = "HIDKeyboardModifierMappingSrc"
    public static let destinationKey = "HIDKeyboardModifierMappingDst"
    static let capsLockUsage: UInt64 = 0x7_0000_0039
    static let f18Usage: UInt64 = 0x7_0000_006D

    /// The virtual key code (`kVK_F18`) the IME receives for the mapped Caps Lock key.
    public static let f18KeyCode: UInt16 = 79

    public static let entry: Entry = [sourceKey: capsLockUsage, destinationKey: f18Usage]

    /// A keyboard's mappings with name7's entry added, the user's own entries kept. Nil when the user
    /// already maps Caps Lock to another key: that mapping wins and name7 leaves the keyboard alone.
    public static func adding(to mappings: [Entry]) -> [Entry]? {
        if mappings.contains(entry) { return mappings }
        guard !mappings.contains(where: { $0[sourceKey] == capsLockUsage }) else { return nil }
        return mappings + [entry]
    }

    /// A keyboard's mappings without name7's entry, the user's own entries kept.
    public static func removing(from mappings: [Entry]) -> [Entry] {
        mappings.filter { $0 != entry }
    }
}
