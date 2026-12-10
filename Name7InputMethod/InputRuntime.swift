import AppKit
import CoreGraphics
import Name7Core

/// The single per-process owner of the shared input state, the active controller and the input menu.
@MainActor
final class InputRuntime {
    static let shared = InputRuntime()

    let state = SharedInputState(defaults: .standard)
    weak var activeController: Name7InputController?
    let menu = NSMenu()

    private let systemCapsLock = SystemCapsLock()
    private var capsLockPresses = CapsLockPressFilter()
    private var stateObservation: ObservationToken?

    func start() {
        stateObservation = state.addObserver { [weak self] change in
            Log.capsLock.notice("mode \(change.mode.rawValue, privacy: .public) reason \(String(describing: change.reason), privacy: .public)")
            self?.showInInputMenu(change)
        }
        releaseSystemCapsLock()
    }

    func activate(_ controller: Name7InputController) {
        activeController = controller
        releaseSystemCapsLock()
    }

    func deactivate(_ controller: Name7InputController) {
        if activeController === controller { activeController = nil }
    }

    /// Routes `event` to the active controller; with none, applies only its effect on `state`.
    func send(_ event: EngineEvent) {
        if let activeController {
            activeController.apply(event, to: activeController.activeClient)
        } else {
            var engine = KeyEngine(state: state)
            _ = engine.handle(event)
        }
    }

    /// The engine state decides the language; after a Caps Lock switch the input menu is told to show
    /// the matching mode, so its icon and name follow. A menu pick already shows there. The change is
    /// reported while the engine is still handling the event, and a client that answered `selectMode`
    /// with `setValue` right away would re-enter the engine, so the call waits for the next main-queue turn.
    private func showInInputMenu(_ change: StateChange) {
        switch change.reason {
        case .capsLockTap, .capsLockLongPress:
            let identifier = change.mode.identifier
            DispatchQueue.main.async { [weak self] in
                self?.activeController?.activeClient?.selectMode(identifier)
            }
        case .inputMenu, .restored:
            break
        }
    }

    func caretRect() -> NSRect? {
        guard let client = activeController?.activeClient else { return nil }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect == .zero ? nil : rect
    }

    /// Classifies a Caps Lock key (keyCode 57) flagsChanged event by the key state at handling time,
    /// which needs no permission and follows the lock, so only the press edge of a tap counts.
    /// The lock is turned off after every edge so it never uppercases text that bypasses the IME;
    /// the system reports that reset with keyCode 255, so it never counts as a tap.
    /// VS Code hands the IME a copy of each press, so a press that reads the same HID flagsChanged
    /// counter as the last counted tap is dropped (see `CapsLockPressFilter`).
    /// Returns whether the event is a new tap.
    func capsLockKeyChanged(timestamp: TimeInterval, lockOn: Bool) -> Bool {
        let keyIsDown = CGEventSource.keyState(.hidSystemState, key: CGKeyCode(CapsLockEdge.capsLockKeyCode))
        let hidCounter = Self.hidFlagsChangedCounter()
        let edge = CapsLockEdge(keyCode: CapsLockEdge.capsLockKeyCode, keyIsDown: keyIsDown)
        let isTap = capsLockPresses.isNewTap(edge, hidCounter: hidCounter)
        systemCapsLock.turnOff()
        let verdict = isTap ? "tap" : edge == .press ? "duplicate" : "ignored"
        Log.capsLock.notice("capslock event t=\(timestamp, format: .fixed(precision: 6), privacy: .public) hid=\(hidCounter, privacy: .public) lock=\(lockOn, privacy: .public) down=\(keyIsDown, privacy: .public) \(verdict, privacy: .public)")
        return isTap
    }

    /// Logs the counter when the IME's own lock reset (keyCode 255) arrives, to show whether the reset moves it.
    func capsLockResetSeen(timestamp: TimeInterval) {
        Log.capsLock.notice("lock reset t=\(timestamp, format: .fixed(precision: 6), privacy: .public) hid=\(Self.hidFlagsChangedCounter(), privacy: .public)")
    }

    private static func hidFlagsChangedCounter() -> UInt32 {
        CGEventSource.counterForEventType(.hidSystemState, eventType: .flagsChanged)
    }

    /// Turns the system lock off when something other than a tap turned it on.
    func releaseSystemCapsLock() {
        guard systemCapsLock.isOn else { return }
        systemCapsLock.turnOff()
        Log.capsLock.notice("system lock released")
    }
}
