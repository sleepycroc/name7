import Foundation

/// The languages name7 types, all inside its one input mode. name7's menu bar item lists them, so a
/// new language is a new case plus its name in that menu and its branch in `KeyEngine`.
public enum InputMode: String, CaseIterable, Sendable {
    case korean
    case english

    var toggled: InputMode { self == .korean ? .english : .korean }
}

public struct StateChange: Equatable, Sendable {
    public enum Reason: Sendable {
        case capsLockTap
        case capsLockLongPress
        /// The user picked the mode in name7's menu.
        case menuPick
        case restored
    }

    public var mode: InputMode
    public var uppercaseLock: Bool
    public var reason: Reason
}

/// Keeps an observer registered until it is cancelled or released.
public final class ObservationToken {
    private let onCancel: () -> Void
    private var cancelled = false

    init(onCancel: @escaping () -> Void) {
        self.onCancel = onCancel
    }

    public func cancel() {
        guard !cancelled else { return }
        cancelled = true
        onCancel()
    }

    deinit { cancel() }
}

/// The Korean/English mode and uppercase lock shared by every key engine of the process.
/// Only Caps Lock signals change it; the last mode is stored in the injected defaults
/// and restored by the next instance.
public final class SharedInputState {
    static let modeKey = "lastInputMode"

    public private(set) var mode: InputMode
    public private(set) var uppercaseLock = false

    private let defaults: UserDefaults
    private var observers: [Int: (StateChange) -> Void] = [:]
    private var nextObserverID = 0
    /// The uppercase lock before the pending tap, kept between a tap and the end of its press so a
    /// long press can undo exactly that tap; nil when no tap is pending.
    private var lockBeforePendingTap: Bool?

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        mode = defaults.string(forKey: Self.modeKey).flatMap(InputMode.init(rawValue:)) ?? .korean
    }

    /// Calls `observer` now with the current state (reason `.restored`) and after every change.
    public func addObserver(_ observer: @escaping (StateChange) -> Void) -> ObservationToken {
        let id = nextObserverID
        nextObserverID += 1
        observers[id] = observer
        observer(StateChange(mode: mode, uppercaseLock: uppercaseLock, reason: .restored))
        return ObservationToken { [weak self] in self?.observers[id] = nil }
    }

    /// Switching the language always turns the uppercase lock off.
    func capsLockTap() {
        lockBeforePendingTap = uppercaseLock
        setMode(mode.toggled)
        uppercaseLock = false
        notify(.capsLockTap)
    }

    /// Undoes the pending tap (its mode toggle and its lock reset), then a press that began in Korean
    /// ends in English with the uppercase lock on, and one that began in English toggles the lock and
    /// stays English.
    func capsLockLongPress() {
        if let lock = lockBeforePendingTap {
            setMode(mode.toggled)
            uppercaseLock = lock
            lockBeforePendingTap = nil
        }
        switch mode {
        case .korean:
            setMode(.english)
            uppercaseLock = true
        case .english:
            uppercaseLock.toggle()
        }
        notify(.capsLockLongPress)
    }

    /// Switches to `newMode` picked in name7's menu; picking the current mode changes nothing and
    /// notifies no one. Like a tap, switching the language turns the uppercase lock off.
    func select(_ newMode: InputMode) {
        guard newMode != mode else { return }
        lockBeforePendingTap = nil
        setMode(newMode)
        uppercaseLock = false
        notify(.menuPick)
    }

    /// Any other input ends the Caps Lock press, so a later long press cannot undo an old tap.
    func endCapsLockPress() {
        lockBeforePendingTap = nil
    }

    private func setMode(_ newMode: InputMode) {
        mode = newMode
        defaults.set(newMode.rawValue, forKey: Self.modeKey)
    }

    private func notify(_ reason: StateChange.Reason) {
        let change = StateChange(mode: mode, uppercaseLock: uppercaseLock, reason: reason)
        for observer in observers.values { observer(change) }
    }
}
