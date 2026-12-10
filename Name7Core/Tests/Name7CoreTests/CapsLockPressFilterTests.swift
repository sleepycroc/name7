import Foundation
import Testing
@testable import Name7Core

private let lockFlag: UInt = 1 << 16
private let editor = "ctl=a cid=1"
private let otherContext = "ctl=b cid=2"

private func press(at timestamp: TimeInterval, via origin: String = editor) -> (CapsLockEdge, CapsLockEvent) {
    (.press, CapsLockEvent(timestamp: timestamp, keyCode: CapsLockEdge.capsLockKeyCode, flags: lockFlag, origin: origin))
}

private func release(at timestamp: TimeInterval, via origin: String = editor) -> (CapsLockEdge, CapsLockEvent) {
    (.release, CapsLockEvent(timestamp: timestamp, keyCode: CapsLockEdge.capsLockKeyCode, flags: 0, origin: origin))
}

/// One tap the way VS Code delivered it: the press, a copy through another input context,
/// then both releases.
private func vsCodeTap(at start: TimeInterval, copyAfter: TimeInterval, firstVia first: String, copyVia copy: String)
    -> [(CapsLockEdge, CapsLockEvent)]
{
    [press(at: start, via: first), press(at: start + copyAfter, via: copy),
     release(at: start + 0.09, via: first), release(at: start + 0.095, via: copy)]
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

@Test func theLoggedVSCodeTapTogglesOnce() {
    // PR #25 log: t=1587110.117781 and .147208 both down=true, then releases at .208973 and .213871.
    let tap = [press(at: 1587110.117781), press(at: 1587110.147208, via: otherContext),
               release(at: 1587110.208973), release(at: 1587110.213871, via: otherContext)]
    #expect(modes(for: tap) == [.english])
}

@Test(arguments: [0.012, 0.020, 0.030, 0.099])
func aCopyThroughAnotherContextTogglesOnce(copyAfter: TimeInterval) {
    let deliveries = vsCodeTap(at: 100, copyAfter: copyAfter, firstVia: editor, copyVia: otherContext)
    #expect(modes(for: deliveries) == [.english])
}

@Test func threeVSCodeTapsToggleThreeTimesWhicheverContextComesFirst() {
    let deliveries = vsCodeTap(at: 100, copyAfter: 0.012, firstVia: editor, copyVia: otherContext)
        + vsCodeTap(at: 101, copyAfter: 0.030, firstVia: otherContext, copyVia: editor)
        + vsCodeTap(at: 102, copyAfter: 0.020, firstVia: editor, copyVia: otherContext)
    #expect(modes(for: deliveries) == [.english, .korean, .english])
}

@Test func theSameEventDeliveredTwiceTogglesOnce() {
    #expect(modes(for: [press(at: 100), press(at: 100), release(at: 100.1), release(at: 100.1)]) == [.english])
    #expect(modes(for: [press(at: 100), release(at: 100.1), press(at: 100), release(at: 100.1)]) == [.english])
}

@Test func realTaps31msApartThroughOneContextToggleEachTime() {
    let withReleases = [press(at: 100.000), release(at: 100.015), press(at: 100.031), release(at: 100.046)]
    #expect(modes(for: withReleases) == [.english, .korean])
    // #20: some taps arrive as a single press event, without a release.
    #expect(modes(for: [press(at: 100.000), press(at: 100.031), press(at: 100.062)]) == [.english, .korean, .english])
}

@Test func realTaps31msApartThroughAlternatingContextsToggleEachTime() {
    let deliveries = [press(at: 100.000), release(at: 100.015),
                      press(at: 100.031, via: otherContext), release(at: 100.046, via: otherContext)]
    #expect(modes(for: deliveries) == [.english, .korean])
}

@Test func aPressThroughAnotherContextAfterTheWindowCounts() {
    let after = CapsLockPressFilter.copyWindow * 1.5
    #expect(modes(for: [press(at: 100), press(at: 100 + after, via: otherContext)]) == [.english, .korean])
}

@Test func releasesAndOtherKeysNeverToggle() {
    var filter = CapsLockPressFilter()
    let (_, event) = press(at: 100.0)
    let counted = [CapsLockEdge.release, .none, .press].map { filter.isNewTap($0, event) }
    #expect(counted == [false, false, true])
    #expect(modes(for: [release(at: 100.0), release(at: 100.0, via: otherContext), release(at: 100.1)]).isEmpty)
}
