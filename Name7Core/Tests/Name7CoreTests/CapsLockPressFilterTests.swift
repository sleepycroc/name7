import Foundation
import Testing
@testable import Name7Core

private let lockFlag: UInt = 1 << 16

private func press(at timestamp: TimeInterval) -> (CapsLockEdge, CapsLockEvent) {
    (.press, CapsLockEvent(timestamp: timestamp, keyCode: CapsLockEdge.capsLockKeyCode, flags: lockFlag))
}

private func release(at timestamp: TimeInterval) -> (CapsLockEdge, CapsLockEvent) {
    (.release, CapsLockEvent(timestamp: timestamp, keyCode: CapsLockEdge.capsLockKeyCode, flags: 0))
}

/// Feeds `deliveries` through one filter, as the shared runtime does for every controller, and
/// returns the mode after each counted tap.
private func modes(for deliveries: [(CapsLockEdge, CapsLockEvent)]) -> [InputMode] {
    let defaults = MemoryDefaults()
    defaults.set(InputMode.korean.rawValue, forKey: SharedInputState.modeKey)
    var engine = KeyEngine(state: SharedInputState(defaults: defaults))
    var filter = CapsLockPressFilter()
    var modes: [InputMode] = []
    for (edge, event) in deliveries where filter.isNewTap(edge, event) {
        _ = engine.handle(.capsLockTap)
        modes.append(engine.state.mode)
    }
    return modes
}

@Test func aPressDeliveredTwiceTogglesOnce() {
    // The issue's VS Code log: each press and release arrives twice, 10-20 ms apart.
    let tap = [press(at: 100.327), press(at: 100.327), release(at: 100.415), release(at: 100.415)]
    #expect(modes(for: tap) == [.english])
}

@Test func threeDoubledTapsToggleThreeTimes() {
    let deliveries = [100.0, 101.0, 102.0].flatMap { start in
        [press(at: start), press(at: start), release(at: start + 0.09), release(at: start + 0.09)]
    }
    #expect(modes(for: deliveries) == [.english, .korean, .english])
}

@Test func twoRealPresses31msApartToggleTwice() {
    let deliveries = [press(at: 100.000), release(at: 100.015), press(at: 100.031), release(at: 100.046)]
    #expect(modes(for: deliveries) == [.english, .korean])
}

@Test func twoRealPressesWithoutAReleaseBetweenToggleTwice() {
    #expect(modes(for: [press(at: 100.000), press(at: 100.031)]) == [.english, .korean])
}

@Test func aDuplicateDeliveredAfterTheReleaseStillTogglesOnce() {
    #expect(modes(for: [press(at: 100.0), release(at: 100.1), press(at: 100.0), release(at: 100.1)]) == [.english])
}

@Test func releasesAndOtherKeysNeverToggle() {
    var filter = CapsLockPressFilter()
    let (_, sameStamp) = press(at: 100.0)
    let counted = [CapsLockEdge.release, .none, .press].map { filter.isNewTap($0, sameStamp) }
    #expect(counted == [false, false, true])
    #expect(modes(for: [release(at: 100.0), release(at: 100.0), release(at: 100.1)]).isEmpty)
}
