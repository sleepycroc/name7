import Foundation
import Testing
import Name7Core

private struct Typed: Equatable, CustomStringConvertible {
    var committed: String
    var composing: String
    var description: String { "committed \"\(committed)\", composing \"\(composing)\"" }
}

private func type(_ jamo: String) -> Typed {
    var composer = HangulComposer()
    var committed = ""
    for character in jamo {
        committed += composer.input(Jamo(rawValue: character)!).committed
    }
    return Typed(committed: committed, composing: composer.composing)
}

// Independent of the composer: Unicode NFD gives conjoining jamo, which these tables spell as
// the QWERTY letters a 2-beolsik typist presses (uppercase = Shift).
private let initialKeys = Array("rRseEfaqQtTdwWczxvg")
private let medialKeys = ["k", "o", "i", "O", "j", "p", "u", "P", "h", "hk", "ho", "hl", "y", "n", "nj", "np", "nl", "b", "m", "ml", "l"]
private let finalKeys = ["r", "R", "rt", "s", "sw", "sg", "e", "f", "fr", "fa", "fq", "ft", "fx", "fv", "fg", "a", "q", "qt", "t", "T", "d", "w", "c", "z", "x", "v", "g"]
private let ansiKeyCodes: [Character: UInt16] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
    "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
    "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
]

private func keyStrokes(for syllable: Character) -> [(keyCode: UInt16, shift: Bool)] {
    var letters = ""
    for scalar in String(syllable).decomposedStringWithCanonicalMapping.unicodeScalars {
        switch scalar.value {
        case 0x1100...0x1112: letters.append(initialKeys[Int(scalar.value - 0x1100)])
        case 0x1161...0x1175: letters += medialKeys[Int(scalar.value - 0x1161)]
        case 0x11A8...0x11C2: letters += finalKeys[Int(scalar.value - 0x11A8)]
        default: Issue.record("unexpected scalar \(scalar) in \(syllable)")
        }
    }
    return letters.map { (ansiKeyCodes[Character($0.lowercased())]!, $0.isUppercase) }
}

@Test func everyPrecomposedSyllableRoundTripsThroughItsKeyStrokes() {
    var failures: [String] = []
    for value in UInt32(0xAC00)...0xD7A3 {
        let syllable = Character(Unicode.Scalar(value)!)
        var composer = HangulComposer()
        var output = ""
        for stroke in keyStrokes(for: syllable) {
            guard let jamo = Dubeolsik.jamo(forKeyCode: stroke.keyCode, shift: stroke.shift) else {
                failures.append("\(syllable): no jamo for key \(stroke.keyCode)")
                continue
            }
            output += composer.input(jamo).committed
        }
        output += composer.flush()
        if output != String(syllable) { failures.append("\(syllable) -> \(output)") }
    }
    #expect(failures.isEmpty, "\(failures.count) of 11172 failed: \(failures.prefix(20))")
}

@Test(arguments: [
    (UInt16(12), Jamo.ㅃ), (13, .ㅉ), (14, .ㄸ), (15, .ㄲ), (17, .ㅆ), (31, .ㅒ), (35, .ㅖ),
])
func shiftGivesTheDoubleJamo(keyCode: UInt16, expected: Jamo) {
    #expect(Dubeolsik.jamo(forKeyCode: keyCode, shift: true) == expected)
}

@Test func shiftOnOtherLettersGivesTheBaseJamo() {
    let doubled: Set<UInt16> = [12, 13, 14, 15, 17, 31, 35]
    for (_, keyCode) in ansiKeyCodes where !doubled.contains(keyCode) {
        let base = Dubeolsik.jamo(forKeyCode: keyCode, shift: false)
        #expect(base != nil)
        #expect(Dubeolsik.jamo(forKeyCode: keyCode, shift: true) == base)
    }
}

@Test(arguments: [UInt16(18), 36, 48, 49, 50, 51, 53, 123])
func nonLetterKeysHaveNoJamo(keyCode: UInt16) {
    #expect(Dubeolsik.jamo(forKeyCode: keyCode, shift: false) == nil)
    #expect(Dubeolsik.jamo(forKeyCode: keyCode, shift: true) == nil)
}

@Test(arguments: [
    ("ㄱㅏㄱㅏ", "가", "가"),
    ("ㄱㅏㄲㅏ", "가", "까"),
    ("ㄱㅏㅆㅏ", "가", "싸"),
    ("ㄷㅏㄹㄱㅏ", "달", "가"),
    ("ㄱㅏㄱㅅㅏ", "각", "사"),
    ("ㄱㅏㄴㅈㅏ", "간", "자"),
    ("ㄱㅏㄴㅎㅏ", "간", "하"),
    ("ㄱㅏㄹㅁㅏ", "갈", "마"),
    ("ㄱㅏㄹㅂㅏ", "갈", "바"),
    ("ㄱㅏㄹㅅㅏ", "갈", "사"),
    ("ㄱㅏㄹㅌㅏ", "갈", "타"),
    ("ㄱㅏㄹㅍㅏ", "갈", "파"),
    ("ㄱㅏㄹㅎㅏ", "갈", "하"),
    ("ㄱㅏㅂㅅㅏ", "갑", "사"),
    ("ㄱㅏㄹㄱㅗㅏ", "갈", "과"),
])
func dokkaebibulMovesTheLastFinalToTheNextSyllable(input: String, committed: String, composing: String) {
    #expect(type(input) == Typed(committed: committed, composing: composing))
}

@Test(arguments: [
    ("ㅗㅏ", "과"), ("ㅗㅐ", "괘"), ("ㅗㅣ", "괴"), ("ㅜㅓ", "궈"), ("ㅜㅔ", "궤"), ("ㅜㅣ", "귀"), ("ㅡㅣ", "긔"),
])
func compoundVowelsCombine(vowels: String, syllable: String) {
    #expect(type("ㄱ" + vowels) == Typed(committed: "", composing: syllable))
}

@Test(arguments: [
    ("ㅗㅏ", "ㅘ"), ("ㅗㅐ", "ㅙ"), ("ㅗㅣ", "ㅚ"), ("ㅜㅓ", "ㅝ"), ("ㅜㅔ", "ㅞ"), ("ㅜㅣ", "ㅟ"), ("ㅡㅣ", "ㅢ"),
])
func standaloneCompoundVowelsCombine(vowels: String, compound: String) {
    #expect(type(vowels) == Typed(committed: "", composing: compound))
}

@Test(arguments: [
    ("ㄱㅅ", "갃"), ("ㄴㅈ", "갅"), ("ㄴㅎ", "갆"), ("ㄹㄱ", "갉"), ("ㄹㅁ", "갊"), ("ㄹㅂ", "갋"),
    ("ㄹㅅ", "갌"), ("ㄹㅌ", "갍"), ("ㄹㅍ", "갎"), ("ㄹㅎ", "갏"), ("ㅂㅅ", "값"),
])
func finalClustersCombine(finals: String, syllable: String) {
    #expect(type("ㄱㅏ" + finals) == Typed(committed: "", composing: syllable))
}

@Test(arguments: [
    ("ㄱㄴ", "ㄱ", "ㄴ"),
    ("ㄱㅅ", "ㄱ", "ㅅ"),
    ("ㅏㅏ", "ㅏ", "ㅏ"),
    ("ㅏㄱ", "ㅏ", "ㄱ"),
    ("ㅏㄱㅏ", "ㅏ", "가"),
    ("ㅇㅏㄸ", "아", "ㄸ"),
    ("ㅇㅏㅃ", "아", "ㅃ"),
    ("ㅇㅏㅉ", "아", "ㅉ"),
    ("ㄱㅏㄱㄱ", "각", "ㄱ"),
    ("ㄱㅏㄹㄱㅅ", "갉", "ㅅ"),
    ("ㄱㅗㅏㅏ", "과", "ㅏ"),
    ("ㄱㅏㅗ", "가", "ㅗ"),
])
func jamoThatCannotJoinStandAlone(input: String, committed: String, composing: String) {
    #expect(type(input) == Typed(committed: committed, composing: composing))
}

@Test func backspaceRemovesOneJamoAtATime() {
    var composer = HangulComposer()
    for jamo in [Jamo.ㄷ, .ㅏ, .ㄹ, .ㄱ] { _ = composer.input(jamo) }
    var seen = [composer.composing]
    while composer.backspace() { seen.append(composer.composing) }
    #expect(seen == ["닭", "달", "다", "ㄷ", ""])
    let removedFromEmpty = composer.backspace()
    #expect(!removedFromEmpty)
}

@Test func backspaceSplitsACompoundVowel() {
    var composer = HangulComposer()
    for jamo in [Jamo.ㄱ, .ㅗ, .ㅏ] { _ = composer.input(jamo) }
    var seen = [composer.composing]
    while composer.backspace() { seen.append(composer.composing) }
    #expect(seen == ["과", "고", "ㄱ", ""])
}

@Test func backspaceAfterDokkaebibulOnlyEditsTheNewSyllable() {
    var composer = HangulComposer()
    var committed = ""
    for jamo in [Jamo.ㄷ, .ㅏ, .ㄹ, .ㄱ, .ㅏ] { committed += composer.input(jamo).committed }
    #expect(committed == "달")
    let removed = composer.backspace()
    #expect(removed)
    #expect(composer.composing == "ㄱ")
    let step = composer.input(.ㅗ)
    #expect(step == ComposeStep(committed: "", composing: "고"))
}

@Test func flushReturnsAndClearsTheComposingSyllable() {
    var composer = HangulComposer()
    for jamo in [Jamo.ㄷ, .ㅏ, .ㄹ, .ㄱ] { _ = composer.input(jamo) }
    let flushed = composer.flush()
    #expect(flushed == "닭")
    #expect(composer.composing == "")
    let flushedAgain = composer.flush()
    #expect(flushedAgain == "")
    let removed = composer.backspace()
    #expect(!removed)
    let step = composer.input(.ㅏ)
    #expect(step == ComposeStep(committed: "", composing: "ㅏ"))
}
