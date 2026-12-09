import AppKit
import Name7Core

/// The single per-process owner of the shared input state, the active controller and the input menu.
@MainActor
final class InputRuntime {
    static let shared = InputRuntime()

    let state = SharedInputState(defaults: .standard)
    weak var activeController: Name7InputController?
    let menu = NSMenu()

    private let systemCapsLock = SystemCapsLock()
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

    /// Every Caps Lock key (keyCode 57) flagsChanged event is one tap, whichever way the system lock
    /// went, and the lock is turned off again so it never uppercases text that bypasses the IME.
    /// The system reports that reset with keyCode 255, so it never counts as a tap.
    func capsLockKeyChanged(lockOn: Bool) {
        systemCapsLock.turnOff()
        Log.capsLock.notice("capslock event lock=\(lockOn, privacy: .public) tap")
    }

    /// Turns the system lock off when something other than a tap turned it on.
    func releaseSystemCapsLock() {
        guard systemCapsLock.isOn else { return }
        systemCapsLock.turnOff()
        Log.capsLock.notice("system lock released")
    }
}
