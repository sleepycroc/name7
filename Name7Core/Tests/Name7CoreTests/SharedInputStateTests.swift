import Foundation
import Testing
@testable import Name7Core

/// Holds the values in memory: a real suite leaves a plist in ~/Library/Preferences even after
/// `removePersistentDomain`. Overrides only the accessors `SharedInputState` and `SettingsStore` use.
final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func string(forKey defaultName: String) -> String? {
        values[defaultName] as? String
    }

    override func object(forKey defaultName: String) -> Any? {
        values[defaultName]
    }

    override func bool(forKey defaultName: String) -> Bool {
        values[defaultName] as? Bool ?? false
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func set(_ value: Bool, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func set(_ value: Double, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func set(_ value: Int, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func removeObject(forKey defaultName: String) {
        values[defaultName] = nil
    }
}

private final class ChangeLog {
    var changes: [StateChange] = []
    var token: ObservationToken?

    init(_ state: SharedInputState) {
        token = state.addObserver { [unowned self] in self.changes.append($0) }
    }
}

@Test func aFreshStoreStartsInKoreanWithoutUppercaseLock() {
    let state = SharedInputState(defaults: MemoryDefaults())
    #expect(state.mode == .korean)
    #expect(!state.uppercaseLock)
}

@Test func addingAnObserverDeliversTheRestoredState() {
    let defaults = MemoryDefaults()
    defaults.set("english", forKey: SharedInputState.modeKey)
    let log = ChangeLog(SharedInputState(defaults: defaults))
    #expect(log.changes == [StateChange(mode: .english, uppercaseLock: false, reason: .restored)])
}

@Test func aNewStateOnTheSameStoreRestoresTheLastMode() {
    let defaults = MemoryDefaults()
    var engine = KeyEngine(state: SharedInputState(defaults: defaults))
    _ = engine.handle(.capsLockTap)
    #expect(engine.state.mode == .english)

    let restored = SharedInputState(defaults: defaults)
    #expect(restored.mode == .english)
    _ = engine.handle(.capsLockTap)
    #expect(SharedInputState(defaults: defaults).mode == .korean)
}

@Test func aCancelledOrReleasedTokenStopsNotifications() {
    let state = SharedInputState(defaults: MemoryDefaults())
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
