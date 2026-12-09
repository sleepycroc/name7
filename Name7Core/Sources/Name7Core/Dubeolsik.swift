/// The standard 2-beolsik layout, keyed by ANSI QWERTY virtual key codes (not characters).
public enum Dubeolsik {
    /// Shift turns ㅂㅈㄷㄱㅅㅐㅔ into ㅃㅉㄸㄲㅆㅒㅖ; other shifted letters give their base jamo.
    /// Returns nil for keys that are not letters.
    public static func jamo(forKeyCode keyCode: UInt16, shift: Bool) -> Jamo? {
        guard let base = layout[keyCode] else { return nil }
        return shift ? shifted[base] ?? base : base
    }

    private static let layout: [UInt16: Jamo] = [
        12: .ㅂ, 13: .ㅈ, 14: .ㄷ, 15: .ㄱ, 17: .ㅅ, 16: .ㅛ, 32: .ㅕ, 34: .ㅑ, 31: .ㅐ, 35: .ㅔ, // q w e r t y u i o p
        0: .ㅁ, 1: .ㄴ, 2: .ㅇ, 3: .ㄹ, 5: .ㅎ, 4: .ㅗ, 38: .ㅓ, 40: .ㅏ, 37: .ㅣ, // a s d f g h j k l
        6: .ㅋ, 7: .ㅌ, 8: .ㅊ, 9: .ㅍ, 11: .ㅠ, 45: .ㅜ, 46: .ㅡ, // z x c v b n m
    ]

    private static let shifted: [Jamo: Jamo] = [
        .ㅂ: .ㅃ, .ㅈ: .ㅉ, .ㄷ: .ㄸ, .ㄱ: .ㄲ, .ㅅ: .ㅆ, .ㅐ: .ㅒ, .ㅔ: .ㅖ,
    ]
}
