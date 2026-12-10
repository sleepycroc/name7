import Testing
@testable import Name7Core

/// One watcher tick: the lock state, whether name7 reads as the current source, and secure input.
private typealias Tick = (lockOn: Bool, name7IsCurrent: Bool, secureInput: Bool)

/// Runs `ticks` through a policy that last saw name7 selected (or not) outside secure input,
/// and returns whether each tick releases the lock.
private func releases(name7Selected: Bool?, _ ticks: [Tick]) -> [Bool] {
    var policy = CapsLockWatchPolicy()
    if let name7Selected {
        policy.observeSource(name7IsCurrent: name7Selected, secureInput: false)
    }
    return ticks.map { policy.shouldRelease(lockOn: $0.lockOn, name7IsCurrent: $0.name7IsCurrent, secureInput: $0.secureInput) }
}

@Test func anOffLockIsNeverTouched() {
    #expect(releases(name7Selected: true, [(false, true, false), (false, false, true), (false, true, true)]) == [false, false, false])
}

@Test func theLockIsReleasedWhileName7IsSelected() {
    #expect(releases(name7Selected: true, [(true, true, false), (true, true, false)]) == [true, true])
}

@Test func anotherSelectedSourceKeepsItsCapsLock() {
    #expect(releases(name7Selected: false, [(true, false, false), (true, false, true)]) == [false, false])
}

@Test func aPasswordFieldThatForcesAnAsciiLayoutStillReleasesTheLock() {
    // Safari password field: secure input on, the current source reads as ABC, the user selected name7.
    #expect(releases(name7Selected: true, [(true, false, true), (true, false, true)]) == [true, true])
}

@Test func aPasswordFieldThatKeepsName7CurrentReleasesTheLock() {
    #expect(releases(name7Selected: nil, [(true, true, true)]) == [true])
}

@Test func switchingSourcesOutsideSecureInputDecides() {
    var policy = CapsLockWatchPolicy()
    policy.observeSource(name7IsCurrent: true, secureInput: false)
    policy.observeSource(name7IsCurrent: false, secureInput: false)
    let afterSwitchingAway = policy.shouldRelease(lockOn: true, name7IsCurrent: false, secureInput: true)
    policy.observeSource(name7IsCurrent: true, secureInput: false)
    let afterSwitchingBack = policy.shouldRelease(lockOn: true, name7IsCurrent: true, secureInput: false)
    #expect(!afterSwitchingAway)
    #expect(afterSwitchingBack)
}

@Test func aSourceChangeSeenUnderSecureInputKeepsName7Selected() {
    var policy = CapsLockWatchPolicy()
    policy.observeSource(name7IsCurrent: true, secureInput: false)
    policy.observeSource(name7IsCurrent: false, secureInput: true)
    let released = policy.shouldRelease(lockOn: true, name7IsCurrent: false, secureInput: true)
    #expect(released)
}

@Test func leavingThePasswordFieldOnAnotherSourceStopsReleasing() {
    #expect(releases(name7Selected: true, [(true, false, true), (true, false, false), (true, false, true)]) == [true, false, false])
}

@Test func nothingIsReleasedBeforeName7WasEverSeen() {
    #expect(releases(name7Selected: nil, [(true, false, true), (true, false, false)]) == [false, false])
}
