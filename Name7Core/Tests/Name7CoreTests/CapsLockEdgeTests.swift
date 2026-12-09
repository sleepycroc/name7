import Testing
@testable import Name7Core

private let capsLock = CapsLockEdge.capsLockKeyCode
private let lockReset: UInt16 = 255
private let leftShift: UInt16 = 56

/// One flagsChanged event as the IME sees it: key code, the lock flag it carries,
/// and whether the physical Caps Lock key is held when it is handled.
private struct FlagsEvent {
    var time: Int
    var keyCode: UInt16
    var lockOn: Bool
    var keyIsDown: Bool
}

/// Builds the events of `count` physical taps the way macOS 26.6 reported them in the issue log:
/// the press toggles the system lock and reports it, the IME's reset arrives `resetDelay` ms later
/// as keyCode 255, and the release reports whatever the lock is at that moment.
private func physicalTaps(count: Int, spacing: Int, hold: Int, resetDelay: Int) -> [FlagsEvent] {
    enum Step { case press, release, reset }
    var steps: [(time: Int, order: Int, step: Step)] = []
    for tap in 0..<count {
        let start = tap * spacing
        steps.append((start, 0, .press))
        steps.append((start + hold, 1, .release))
        steps.append((start + resetDelay, 2, .reset))
    }
    steps.sort { ($0.time, $0.order) < ($1.time, $1.order) }

    var lockOn = false
    var keyIsDown = false
    return steps.map { time, _, step in
        switch step {
        case .press:
            lockOn.toggle()
            keyIsDown = true
            return FlagsEvent(time: time, keyCode: capsLock, lockOn: lockOn, keyIsDown: true)
        case .release:
            keyIsDown = false
            return FlagsEvent(time: time, keyCode: capsLock, lockOn: lockOn, keyIsDown: false)
        case .reset:
            lockOn = false
            return FlagsEvent(time: time, keyCode: lockReset, lockOn: false, keyIsDown: keyIsDown)
        }
    }
}

/// Feeds `events` to a key engine the way the controller does and returns the mode after each toggle.
private func toggles(for events: [FlagsEvent]) -> [InputMode] {
    let suite = TestDefaults()
    suite.defaults.set(InputMode.korean.rawValue, forKey: SharedInputState.modeKey)
    var engine = KeyEngine(state: SharedInputState(defaults: suite.defaults))
    var modes: [InputMode] = []
    for event in events where CapsLockEdge(keyCode: event.keyCode, keyIsDown: event.keyIsDown) == .press {
        _ = engine.handle(.capsLockTap)
        modes.append(engine.state.mode)
    }
    return modes
}

private func alternating(_ count: Int) -> [InputMode] {
    (0..<count).map { $0.isMultiple(of: 2) ? InputMode.english : .korean }
}

@Test func pressIsTheOnlyTapEdge() {
    #expect(CapsLockEdge(keyCode: capsLock, keyIsDown: true) == .press)
    #expect(CapsLockEdge(keyCode: capsLock, keyIsDown: false) == .release)
    #expect(CapsLockEdge(keyCode: lockReset, keyIsDown: true) == CapsLockEdge.none)
    #expect(CapsLockEdge(keyCode: lockReset, keyIsDown: false) == CapsLockEdge.none)
    #expect(CapsLockEdge(keyCode: leftShift, keyIsDown: true) == CapsLockEdge.none)
}

@Test func theLoggedPressReleasePairsToggleOncePerTap() {
    // 04:59:19.094 lock=true / 19.180 lock=false and the other pairs from the issue log.
    let events = physicalTaps(count: 4, spacing: 700, hold: 100, resetDelay: 13)
    #expect(events.filter { $0.keyCode == capsLock }.map(\.lockOn) == [true, false, true, false, true, false, true, false])
    #expect(toggles(for: events) == alternating(4))
}

@Test(arguments: [(spacing: 50, hold: 30), (spacing: 100, hold: 60), (spacing: 200, hold: 100), (spacing: 700, hold: 110)])
func tenPhysicalTapsToggleExactlyTenTimes(spacing: Int, hold: Int) {
    for resetDelay in [5, 13, 40, 74] {
        let events = physicalTaps(count: 10, spacing: spacing, hold: hold, resetDelay: resetDelay)
        #expect(events.count == 30)
        #expect(toggles(for: events) == alternating(10), "spacing \(spacing) ms, reset after \(resetDelay) ms")
    }
}

@Test func aPressThatArrivesBeforeThePreviousResetStillToggles() {
    // The reset of the first tap lands after the second press, so that press reports lock=false.
    let events = physicalTaps(count: 2, spacing: 50, hold: 20, resetDelay: 74)
    let presses = events.filter { $0.keyCode == capsLock && $0.keyIsDown }
    #expect(presses.map(\.lockOn) == [true, false])
    #expect(toggles(for: events) == alternating(2))
}

@Test func tapsThatArriveAsASingleEventToggleOnceEach() {
    let events = physicalTaps(count: 5, spacing: 50, hold: 30, resetDelay: 13).filter { $0.keyIsDown }
    #expect(toggles(for: events) == alternating(5))
}

@Test func releasesAndLockResetsAloneNeverToggle() {
    let events = physicalTaps(count: 10, spacing: 50, hold: 30, resetDelay: 13)
        .filter { !($0.keyCode == capsLock && $0.keyIsDown) }
    #expect(events.count == 20)
    #expect(toggles(for: events).isEmpty)
    let resets = (0..<10).map { FlagsEvent(time: $0 * 50, keyCode: lockReset, lockOn: $0.isMultiple(of: 2), keyIsDown: true) }
    #expect(toggles(for: resets).isEmpty)
}
