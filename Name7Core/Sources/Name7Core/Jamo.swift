/// A jamo that a 2-beolsik key produces, stored as its Hangul Compatibility Jamo character.
/// Compound vowels and final consonant clusters are not keys; the composer builds them.
public enum Jamo: Character, CaseIterable, Sendable {
    case ㄱ = "ㄱ", ㄲ = "ㄲ", ㄴ = "ㄴ", ㄷ = "ㄷ", ㄸ = "ㄸ", ㄹ = "ㄹ", ㅁ = "ㅁ"
    case ㅂ = "ㅂ", ㅃ = "ㅃ", ㅅ = "ㅅ", ㅆ = "ㅆ", ㅇ = "ㅇ", ㅈ = "ㅈ", ㅉ = "ㅉ"
    case ㅊ = "ㅊ", ㅋ = "ㅋ", ㅌ = "ㅌ", ㅍ = "ㅍ", ㅎ = "ㅎ"
    case ㅏ = "ㅏ", ㅐ = "ㅐ", ㅑ = "ㅑ", ㅒ = "ㅒ", ㅓ = "ㅓ", ㅔ = "ㅔ", ㅕ = "ㅕ"
    case ㅖ = "ㅖ", ㅗ = "ㅗ", ㅛ = "ㅛ", ㅜ = "ㅜ", ㅠ = "ㅠ", ㅡ = "ㅡ", ㅣ = "ㅣ"

    public var isVowel: Bool {
        switch self {
        case .ㅏ, .ㅐ, .ㅑ, .ㅒ, .ㅓ, .ㅔ, .ㅕ, .ㅖ, .ㅗ, .ㅛ, .ㅜ, .ㅠ, .ㅡ, .ㅣ: true
        default: false
        }
    }
}
