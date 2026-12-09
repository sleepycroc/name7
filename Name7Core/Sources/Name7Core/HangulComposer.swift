/// The result of feeding one jamo: text that is final, and the syllable still being composed.
public struct ComposeStep: Equatable, Sendable {
    public var committed: String
    public var composing: String

    public init(committed: String, composing: String) {
        self.committed = committed
        self.composing = composing
    }
}

/// Standard 2-beolsik composition: 도깨비불, 겹받침 and 복합모음, no 모아치기 (input order decides the result).
/// A jamo that cannot join the current syllable commits it and starts a new one;
/// a syllable that cannot form is shown as standalone jamo.
public struct HangulComposer: Sendable {
    private var initial: Jamo?
    private var medial: [Jamo] = []
    private var final: [Jamo] = []

    public init() {}

    public var composing: String {
        guard let initial else {
            return medial.isEmpty ? "" : String(HangulTables.compose(medial))
        }
        guard !medial.isEmpty else { return String(initial.rawValue) }
        let l = HangulTables.initials.firstIndex(of: initial)!
        let v = HangulTables.medials.firstIndex(of: HangulTables.compose(medial))!
        let t = final.isEmpty ? 0 : HangulTables.finals.firstIndex(of: HangulTables.compose(final))! + 1
        return String(Character(Unicode.Scalar(0xAC00 + (l * 21 + v) * 28 + t)!))
    }

    public mutating func input(_ jamo: Jamo) -> ComposeStep {
        let committed = jamo.isVowel ? addVowel(jamo) : addConsonant(jamo)
        return ComposeStep(committed: committed, composing: composing)
    }

    /// Removes the last jamo of the composing syllable; false when nothing is composing.
    public mutating func backspace() -> Bool {
        if !final.isEmpty {
            final.removeLast()
        } else if !medial.isEmpty {
            medial.removeLast()
        } else if initial != nil {
            initial = nil
        } else {
            return false
        }
        return true
    }

    /// Returns the composing syllable and clears it.
    public mutating func flush() -> String {
        let text = composing
        initial = nil
        medial = []
        final = []
        return text
    }

    private mutating func addConsonant(_ consonant: Jamo) -> String {
        if initial != nil, !medial.isEmpty {
            switch final.count {
            case 0 where HangulTables.finals.contains(consonant.rawValue),
                 1 where HangulTables.finalClusters[[final[0], consonant]] != nil:
                final.append(consonant)
                return ""
            default:
                break
            }
        }
        return restart(with: consonant)
    }

    private mutating func addVowel(_ vowel: Jamo) -> String {
        if !final.isEmpty {
            // 도깨비불: the last final consonant moves to the next syllable.
            let moved = final.removeLast()
            let committed = flush()
            initial = moved
            medial = [vowel]
            return committed
        }
        if medial.isEmpty {
            medial = [vowel]
            return ""
        }
        if medial.count == 1, HangulTables.compoundVowels[[medial[0], vowel]] != nil {
            medial.append(vowel)
            return ""
        }
        return restart(with: vowel)
    }

    private mutating func restart(with jamo: Jamo) -> String {
        let committed = flush()
        if jamo.isVowel {
            medial = [jamo]
        } else {
            initial = jamo
        }
        return committed
    }
}

private enum HangulTables {
    static let initials: [Jamo] = [
        .ㄱ, .ㄲ, .ㄴ, .ㄷ, .ㄸ, .ㄹ, .ㅁ, .ㅂ, .ㅃ, .ㅅ, .ㅆ, .ㅇ, .ㅈ, .ㅉ, .ㅊ, .ㅋ, .ㅌ, .ㅍ, .ㅎ,
    ]
    static let medials = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    static let finals = Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")

    static let compoundVowels: [[Jamo]: Character] = [
        [.ㅗ, .ㅏ]: "ㅘ", [.ㅗ, .ㅐ]: "ㅙ", [.ㅗ, .ㅣ]: "ㅚ",
        [.ㅜ, .ㅓ]: "ㅝ", [.ㅜ, .ㅔ]: "ㅞ", [.ㅜ, .ㅣ]: "ㅟ",
        [.ㅡ, .ㅣ]: "ㅢ",
    ]
    static let finalClusters: [[Jamo]: Character] = [
        [.ㄱ, .ㅅ]: "ㄳ", [.ㄴ, .ㅈ]: "ㄵ", [.ㄴ, .ㅎ]: "ㄶ",
        [.ㄹ, .ㄱ]: "ㄺ", [.ㄹ, .ㅁ]: "ㄻ", [.ㄹ, .ㅂ]: "ㄼ", [.ㄹ, .ㅅ]: "ㄽ",
        [.ㄹ, .ㅌ]: "ㄾ", [.ㄹ, .ㅍ]: "ㄿ", [.ㄹ, .ㅎ]: "ㅀ",
        [.ㅂ, .ㅅ]: "ㅄ",
    ]

    static func compose(_ jamo: [Jamo]) -> Character {
        if jamo.count == 1 { return jamo[0].rawValue }
        return compoundVowels[jamo] ?? finalClusters[jamo]!
    }
}
