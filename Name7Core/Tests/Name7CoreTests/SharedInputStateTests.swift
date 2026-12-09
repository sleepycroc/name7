import Foundation
import Testing
@testable import Name7Core

final class TestDefaults {
    let name = "name7.tests.\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: name)!
    }

    deinit { defaults.removePersistentDomain(forName: name) }
}

private final class ChangeLog {
    var changes: [StateChange] = []
    var token: ObservationToken?

    init(_ state: SharedInputState) {
        token = state.addObserver { [unowned self] in self.changes.append($0) }
    }
}

@Test func aFreshSuiteStartsInKoreanWithoutUppercaseLock() {
    let suite = TestDefaults()
    let state = SharedInputState(defaults: suite.defaults)
    #expect(state.mode == .korean)
    #expect(!state.uppercaseLock)
}

@Test func addingAnObserverDeliversTheRestoredState() {
    let suite = TestDefaults()
    suite.defaults.set("english", forKey: SharedInputState.modeKey)
    let log = ChangeLog(SharedInputState(defaults: suite.defaults))
    #expect(log.changes == [StateChange(mode: .english, uppercaseLock: false, reason: .restored)])
}

@Test func aNewStateOnTheSameSuiteRestoresTheLastMode() {
    let suite = TestDefaults()
    var engine = KeyEngine(state: SharedInputState(defaults: suite.defaults))
    _ = engine.handle(.capsLockTap)
    #expect(engine.state.mode == .english)

    let restored = SharedInputState(defaults: suite.defaults)
    #expect(restored.mode == .english)
    _ = engine.handle(.capsLockTap)
    #expect(SharedInputState(defaults: suite.defaults).mode == .korean)
}

@Test func aCancelledOrReleasedTokenStopsNotifications() {
    let suite = TestDefaults()
    let state = SharedInputState(defaults: suite.defaults)
    var engine = KeyEngine(state: state)
    var cancelledCount = 0
    var releasedCount = 0
    var keptCount = 0
    let cancelled = state.addObserver { _ in cancelledCount += 1 }
    var released: ObservationToken? = state.addObserver { _ in releasedCount += 1 }
    let kept = state.addObserver { _ in keptCount += 1 }

    cancelled.cancel()
    released = nil
    _ = engine.handle(.capsLockTap)

    #expect(cancelledCount == 1)
    #expect(releasedCount == 1)
    #expect(keptCount == 2)
    withExtendedLifetime((released, kept)) {}
}
