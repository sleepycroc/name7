import Foundation

/// The languages name7 types. Each case is one input mode of the input method: its identifier is the
/// mode's `TISInputSourceID` in the IME's Info.plist, which also gives it its menu name and icon, so
/// a new language is a new case plus its plist mode, strings, icon and engine branch.
public enum InputMode: String, CaseIterable, Sendable {
    case korean
    case english

    /// The input source identifier of this mode, `<bundle identifier>.<raw value>`.
    public var identifier: String { InputMethodIdentity.bundleIdentifier + "." + rawValue }

    /// The mode whose input source identifier is `identifier`; nil for any other source.
    public init?(identifier: String) {
        guard let mode = Self.allCases.first(where: { $0.identifier == identifier }) else { return nil }
        self = mode
    }

    var toggled: InputMode { self == .korean ? .english : .korean }
}

public struct StateChange: Equatable, Sendable {
    public enum Reason: Sendable {
        case capsLockTap
        case capsLockLongPress
        /// The user picked the mode in the input menu.
        case inputMenu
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

    /// Switches to `newMode` picked in the input menu. Picking the current mode changes nothing, not
    /// even a pending tap, and notifies no one, so the menu echoing a switch name7 made itself between
    /// a press and its release cannot break a long press. Like a tap, switching the language turns the
    /// uppercase lock off.
    func select(_ newMode: InputMode) {
        guard newMode != mode else { return }
        lockBeforePendingTap = nil
        setMode(newMode)
        uppercaseLock = false
        notify(.inputMenu)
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
