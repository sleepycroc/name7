import Foundation
import Testing
@testable import Name7Core

private let keyCodes: [Character: UInt16] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
    "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
    "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
]
private let returnKey: UInt16 = 36
private let tab: UInt16 = 48
private let space: UInt16 = 49
private let backquote: UInt16 = 50
private let backspace: UInt16 = 51
private let escape: UInt16 = 53
private let leftArrow: UInt16 = 123
private let digitOne: UInt16 = 18

private func key(_ keyCode: UInt16, _ modifiers: KeyModifiers = []) -> EngineEvent {
    .key(keyCode: keyCode, characters: "", modifiers: modifiers)
}

private func letter(_ character: Character, _ modifiers: KeyModifiers = []) -> EngineEvent {
    key(keyCodes[character]!, modifiers)
}

private struct Fixture {
    let defaults = MemoryDefaults()
    var engine: KeyEngine
    var state: SharedInputState { engine.state }

    init(mode: InputMode = .korean) {
        defaults.set(mode.rawValue, forKey: SharedInputState.modeKey)
        engine = KeyEngine(state: SharedInputState(defaults: defaults))
    }

    /// Types QWERTY letters (uppercase = Shift) and returns every output.
    mutating func type(_ letters: String) -> [EngineOutput] {
        letters.map { engine.handle(letter(Character($0.lowercased()), $0.isUppercase ? .shift : [])) }
    }
}

@Test func hundredTapsToggleAndNotifyExactlyHundredTimes() {
    var fixture = Fixture()
    var taps: [InputMode] = []
    let token = fixture.state.addObserver { change in
        if change.reason == .capsLockTap { taps.append(change.mode) }
    }
    var modes: [InputMode] = []
    for _ in 0..<100 {
        _ = fixture.engine.handle(.capsLockTap)
        modes.append(fixture.state.mode)
    }
    let expected = (0..<100).map { $0.isMultiple(of: 2) ? InputMode.english : .korean }
    #expect(modes == expected)
    #expect(taps == expected)
    token.cancel()
}

@Test func tapWhileComposingCommitsAndTheNextKeyUsesTheNewMode() {
    var fixture = Fixture()
    #expect(fixture.type("gks").last == EngineOutput(insert: "", marked: "한"))
    #expect(fixture.engine.handle(.capsLockTap) == EngineOutput(insert: "한", marked: nil))
    #expect(fixture.engine.handle(letter("g")) == EngineOutput(insert: "g"))
    #expect(fixture.engine.handle(.capsLockTap) == EngineOutput())
    #expect(fixture.engine.handle(letter("g")) == EngineOutput(marked: "ㅎ"))
}

@Test func longPressFromKoreanSwitchesToEnglishWithUppercaseLockThenTogglesItOff() {
    var fixture = Fixture()
    var changes: [StateChange] = []
    let token = fixture.state.addObserver { changes.append($0) }

    _ = fixture.engine.handle(.capsLockTap)
    #expect(fixture.engine.handle(.capsLockLongPress) == EngineOutput())
    #expect(fixture.state.mode == .english)
    #expect(fixture.state.uppercaseLock)
    #expect(SharedInputState(defaults: fixture.defaults).mode == .english)
    #expect(fixture.type("abc").map(\.insert).joined() == "ABC")

    _ = fixture.engine.handle(.capsLockTap)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(!fixture.state.uppercaseLock)
    #expect(fixture.type("abc").map(\.insert).joined() == "abc")
    #expect(changes == [
        StateChange(mode: .korean, uppercaseLock: false, reason: .restored),
        StateChange(mode: .english, uppercaseLock: false, reason: .capsLockTap),
        StateChange(mode: .english, uppercaseLock: true, reason: .capsLockLongPress),
        StateChange(mode: .korean, uppercaseLock: false, reason: .capsLockTap),
        StateChange(mode: .english, uppercaseLock: false, reason: .capsLockLongPress),
    ])
    token.cancel()
}

@Test func longPressFromKoreanCommitsTheCompositionAndAlwaysTurnsTheLockOn() {
    var fixture = Fixture()
    _ = fixture.type("rk")
    #expect(fixture.engine.handle(.capsLockLongPress) == EngineOutput(insert: "가", marked: nil))
    #expect(fixture.state.mode == .english)
    #expect(fixture.state.uppercaseLock)

    // A long press whose tap was already ended by a key still starts from Korean and turns the lock on.
    _ = fixture.engine.handle(.capsLockTap)
    _ = fixture.engine.handle(letter("r"))
    #expect(fixture.state.mode == .korean)
    #expect(!fixture.state.uppercaseLock)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(fixture.state.uppercaseLock)
}

@Test func aTapThatSwitchesTheLanguageTurnsTheUppercaseLockOff() {
    var fixture = Fixture(mode: .english)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.uppercaseLock)
    #expect(fixture.engine.handle(letter("a")) == EngineOutput(insert: "A"))

    _ = fixture.engine.handle(.capsLockTap)
    #expect(fixture.state.mode == .korean)
    #expect(!fixture.state.uppercaseLock)

    _ = fixture.engine.handle(.capsLockTap)
    #expect(fixture.state.mode == .english)
    #expect(!fixture.state.uppercaseLock)
    #expect(fixture.type("abc").map(\.insert).joined() == "abc")
}

@Test func englishLongPressTogglesTheLockItHadBeforeItsOwnTap() {
    var fixture = Fixture(mode: .english)
    _ = fixture.engine.handle(.capsLockTap)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(fixture.state.uppercaseLock)

    // The tap clears the lock, but the long press undoes that before toggling, so the lock goes off.
    _ = fixture.engine.handle(.capsLockTap)
    #expect(!fixture.state.uppercaseLock)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(!fixture.state.uppercaseLock)
}

@Test func longPressWithoutAPendingTapOnlyTogglesUppercaseLock() {
    var fixture = Fixture()
    _ = fixture.engine.handle(.capsLockTap)
    _ = fixture.engine.handle(letter("a"))
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(fixture.state.uppercaseLock)

    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(!fixture.state.uppercaseLock)
}

@Test func pickingAModeInTheInputMenuCommitsAndSwitches() {
    var fixture = Fixture()
    var changes: [StateChange] = []
    let token = fixture.state.addObserver { changes.append($0) }

    _ = fixture.type("rk")
    #expect(fixture.engine.handle(.selectMode(.english)) == EngineOutput(insert: "가", marked: nil))
    #expect(fixture.engine.handle(letter("g")) == EngineOutput(insert: "g"))
    #expect(SharedInputState(defaults: fixture.defaults).mode == .english)

    // The menu echoes every switch name7 makes; picking the current mode changes and notifies nothing.
    _ = fixture.engine.handle(.capsLockTap)
    #expect(fixture.engine.handle(.selectMode(.korean)) == EngineOutput())
    #expect(changes == [
        StateChange(mode: .korean, uppercaseLock: false, reason: .restored),
        StateChange(mode: .english, uppercaseLock: false, reason: .inputMenu),
        StateChange(mode: .korean, uppercaseLock: false, reason: .capsLockTap),
    ])
    token.cancel()
}

@Test func pickingAnotherModeTurnsTheUppercaseLockOff() {
    var fixture = Fixture(mode: .english)
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.uppercaseLock)
    _ = fixture.engine.handle(.selectMode(.korean))
    #expect(fixture.state.mode == .korean)
    #expect(!fixture.state.uppercaseLock)
}

@Test func theMenuEchoOfATapKeepsItsLongPress() {
    var fixture = Fixture(mode: .english)
    _ = fixture.engine.handle(.capsLockLongPress)
    _ = fixture.engine.handle(.capsLockTap)
    _ = fixture.engine.handle(.selectMode(.korean))
    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.mode == .english)
    #expect(!fixture.state.uppercaseLock)
}

@Test func twoEnginesSharingOneStateSeeTheSameMode() {
    var first = Fixture()
    var second = KeyEngine(state: first.state)
    _ = first.engine.handle(.capsLockTap)
    #expect(second.state.mode == .english)
    #expect(second.handle(letter("a")) == EngineOutput(insert: "a"))
    _ = second.handle(.capsLockTap)
    #expect(first.state.mode == .korean)
    #expect(first.engine.handle(letter("a")) == EngineOutput(marked: "ㅁ"))
}

@Test func koreanLettersComposeThroughDubeolsik() {
    var fixture = Fixture()
    let outputs = fixture.type("gksrmf")
    #expect(outputs.map(\.insert).joined() == "한")
    #expect(outputs.last == EngineOutput(insert: "", marked: "글"))
    #expect(fixture.type("Rk") == [EngineOutput(insert: "글", marked: "ㄲ"), EngineOutput(marked: "까")])
}

@Test func koreanLettersIgnoreTheCapsLockFlag() {
    var fixture = Fixture()
    #expect(fixture.engine.handle(letter("r", .capsLock)) == EngineOutput(marked: "ㄱ"))
}

@Test(arguments: [KeyModifiers.option, .command, .control])
func koreanLettersWithAModifierCommitAndPassThrough(modifier: KeyModifiers) {
    var fixture = Fixture()
    _ = fixture.type("rk")
    #expect(fixture.engine.handle(letter("a", modifier)) == EngineOutput(insert: "가", passThrough: true))
}

@Test func englishLettersFollowShiftAndUppercaseLockOnly() {
    var fixture = Fixture(mode: .english)
    #expect(fixture.engine.handle(letter("a")) == EngineOutput(insert: "a"))
    #expect(fixture.engine.handle(letter("a", .shift)) == EngineOutput(insert: "A"))
    #expect(fixture.engine.handle(letter("a", .capsLock)) == EngineOutput(insert: "a"))
    #expect(fixture.engine.handle(letter("a", [.capsLock, .shift])) == EngineOutput(insert: "A"))

    _ = fixture.engine.handle(.capsLockLongPress)
    #expect(fixture.state.uppercaseLock)
    #expect(fixture.engine.handle(letter("a")) == EngineOutput(insert: "A"))
    #expect(fixture.engine.handle(letter("a", .shift)) == EngineOutput(insert: "A"))
}

@Test func englishLettersMapEveryAnsiKeyCode() {
    var fixture = Fixture(mode: .english)
    let typed = keyCodes.sorted { $0.key < $1.key }.map { fixture.engine.handle(key($0.value)).insert }
    #expect(typed.joined() == "abcdefghijklmnopqrstuvwxyz")
}

@Test(arguments: [InputMode.korean, .english], [KeyModifiers(), .shift])
func everyLetterKeyIsHandledInBothModes(mode: InputMode, modifiers: KeyModifiers) {
    for (character, keyCode) in keyCodes {
        var fixture = Fixture(mode: mode)
        let output = fixture.engine.handle(key(keyCode, modifiers))
        switch mode {
        case .korean:
            #expect(output.insert.isEmpty && output.marked?.isEmpty == false, "\(character)")
        case .english:
            let expected = modifiers.contains(.shift) ? character.uppercased() : String(character)
            #expect(output == EngineOutput(insert: expected), "\(character)")
        }
    }
}

@Test(arguments: [KeyModifiers.option, .command, .control])
func englishLettersWithAModifierPassThrough(modifier: KeyModifiers) {
    var fixture = Fixture(mode: .english)
    #expect(fixture.engine.handle(letter("a", modifier)) == EngineOutput(passThrough: true))
}

@Test func koreanBackquoteCommitsAndInsertsWon() {
    var fixture = Fixture()
    _ = fixture.type("rk")
    #expect(fixture.engine.handle(key(backquote)) == EngineOutput(insert: "가₩"))
    #expect(fixture.engine.handle(key(backquote, .shift)) == EngineOutput(passThrough: true))
}

@Test func englishBackquotePassesThrough() {
    var fixture = Fixture(mode: .english)
    #expect(fixture.engine.handle(key(backquote)) == EngineOutput(passThrough: true))
}

@Test func backspaceDeletesOneJamoWhileComposingThenPassesThrough() {
    var fixture = Fixture()
    _ = fixture.type("ekfr")
    #expect(fixture.engine.handle(key(backspace)) == EngineOutput(marked: "달"))
    #expect(fixture.engine.handle(key(backspace)) == EngineOutput(marked: "다"))
    #expect(fixture.engine.handle(key(backspace)) == EngineOutput(marked: "ㄷ"))
    #expect(fixture.engine.handle(key(backspace)) == EngineOutput(marked: nil))
    #expect(fixture.engine.handle(key(backspace)) == EngineOutput(passThrough: true))
}

@Test(arguments: [space, returnKey, tab, escape, leftArrow, digitOne])
func nonLetterKeysCommitAndPassThrough(keyCode: UInt16) {
    var fixture = Fixture()
    _ = fixture.type("rk")
    #expect(fixture.engine.handle(key(keyCode)) == EngineOutput(insert: "가", passThrough: true))
    #expect(fixture.engine.handle(key(keyCode)) == EngineOutput(passThrough: true))
}

@Test func commitRequestCommitsAndClearsMarkedText() {
    var fixture = Fixture()
    _ = fixture.type("rk")
    #expect(fixture.engine.handle(.commit) == EngineOutput(insert: "가", marked: nil))
    #expect(fixture.engine.handle(.commit) == EngineOutput())
    #expect(fixture.engine.handle(letter("k")) == EngineOutput(marked: "ㅏ"))
}
