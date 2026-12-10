import Testing
@testable import Name7Core

/// One keyCode-57 event as the runtime sees it: its press/release edge and the HID flagsChanged
/// counter read while handling it.
private typealias Delivery = (edge: CapsLockEdge, hidCounter: UInt32)

/// Feeds `deliveries` through one filter, as the shared runtime does, and returns the mode after each counted tap.
private func modes(for deliveries: [Delivery]) -> [InputMode] {
    let defaults = MemoryDefaults()
    defaults.set(InputMode.korean.rawValue, forKey: SharedInputState.modeKey)
    var engine = KeyEngine(state: SharedInputState(defaults: defaults))
    var filter = CapsLockPressFilter()
    var modes: [InputMode] = []
    for delivery in deliveries where filter.isNewTap(delivery.edge, hidCounter: delivery.hidCounter) {
        _ = engine.handle(.capsLockTap)
        modes.append(engine.state.mode)
    }
    return modes
}

@Test func aCopyThatReadsTheSameCounterTogglesOnce() {
    // VS Code, 38cfe2d log: two down=true presses 29 ms apart, then two releases; one HID press.
    let tap: [Delivery] = [(.press, 41), (.press, 41), (.release, 42), (.release, 42)]
    #expect(modes(for: tap) == [.english])
}

@Test func threeDoubledTapsToggleThreeTimes() {
    let deliveries: [Delivery] = [
        (.press, 10), (.press, 10), (.release, 11), (.release, 11),
        (.press, 12), (.press, 12), (.release, 13), (.release, 13),
        (.press, 14), (.press, 14), (.release, 15), (.release, 15),
    ]
    #expect(modes(for: deliveries) == [.english, .korean, .english])
}

@Test func aPressWithAnIncrementedCounterIsANewTap() {
    // Real taps 31 ms apart: each HID press moves the counter, with or without a delivered release.
    #expect(modes(for: [(.press, 10), (.release, 11), (.press, 12), (.release, 13)]) == [.english, .korean])
    #expect(modes(for: [(.press, 10), (.press, 11), (.press, 12)]) == [.english, .korean, .english])
}

@Test func aCopyAfterAnotherTapStillCountsTheNewCounterOnce() {
    #expect(modes(for: [(.press, 10), (.press, 12), (.press, 12), (.press, 10)]) == [.english, .korean, .english])
}

@Test func releasesAndOtherKeysNeverToggle() {
    var filter = CapsLockPressFilter()
    let counted = [CapsLockEdge.release, .none, .press, .press].map { filter.isNewTap($0, hidCounter: 7) }
    #expect(counted == [false, false, true, false])
    #expect(modes(for: [(.release, 1), (.release, 1), (.release, 2), (.none, 3)]).isEmpty)
}
