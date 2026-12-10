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
        stateObservation = state.addObserver { change in
            Log.capsLock.notice("mode \(change.mode.rawValue, privacy: .public) reason \(String(describing: change.reason), privacy: .public)")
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

    func caretRect() -> NSRect? {
        guard let client = activeController?.activeClient else { return nil }
        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        return rect == .zero ? nil : rect
    }

    /// Classifies a Caps Lock key (keyCode 57) flagsChanged event by the physical key state, which
    /// needs no permission, so only the press edge of a tap counts, whichever way the system lock went.
    /// The lock is turned off after every edge so it never uppercases text that bypasses the IME;
    /// the system reports that reset with keyCode 255, so it never counts as a tap.
    /// VS Code delivers a copy of each press through another input context, so copies are
    /// recognized here, in the one runtime that sees every controller (see `CapsLockPressFilter`).
    /// Returns whether the event is a new tap.
    /// `source` names the controller, client and event origin in the log line.
    func capsLockKeyChanged(_ event: CapsLockEvent, lockOn: Bool, source: String) -> Bool {
        let keyIsDown = CGEventSource.keyState(.hidSystemState, key: CGKeyCode(CapsLockEdge.capsLockKeyCode))
        let edge = CapsLockEdge(keyCode: event.keyCode, keyIsDown: keyIsDown)
        let isTap = capsLockPresses.isNewTap(edge, event)
        systemCapsLock.turnOff()
        let verdict = isTap ? "tap" : edge == .press ? "duplicate" : "ignored"
        Log.capsLock.notice("capslock event t=\(event.timestamp, format: .fixed(precision: 6), privacy: .public) lock=\(lockOn, privacy: .public) down=\(keyIsDown, privacy: .public) \(verdict, privacy: .public) \(source, privacy: .public)")
        return isTap
    }

    /// Turns the system lock off when something other than a tap turned it on.
    func releaseSystemCapsLock() {
        guard systemCapsLock.isOn else { return }
        systemCapsLock.turnOff()
        Log.capsLock.notice("system lock released")
    }
}
