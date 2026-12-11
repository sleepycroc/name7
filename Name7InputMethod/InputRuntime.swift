import AppKit
import Carbon
import Name7Core

/// The single per-process owner of the shared input state, the active controller and name7's menu,
/// the menu of its menu bar item.
@MainActor
final class InputRuntime {
    static let shared = InputRuntime()

    let state = SharedInputState(defaults: .standard)
    weak var activeController: Name7InputController?
    let menu = NSMenu()

    /// True while the long-press option sees the Caps Lock key down. The indicator waits for the
    /// release before showing a tap, and `capsLockReleased` tells it the key went up.
    var capsLockHeld = false {
        didSet {
            if oldValue, !capsLockHeld { capsLockReleased?() }
        }
    }
    var capsLockReleased: (() -> Void)?

    /// Whether name7 is the selected input source; `selectionChanged` tells the indicator when it is read again.
    private(set) var isSelected = false
    var selectionChanged: (() -> Void)?

    private let systemCapsLock = SystemCapsLock()
    private lazy var capsLockHotKey = CapsLockHotKey()
    private var stateObservation: ObservationToken?
    private var sourceObservation: NSObjectProtocol?

    func start() {
        stateObservation = state.addObserver { [weak self] change in
            Log.capsLock.notice("mode \(change.mode.rawValue, privacy: .public) reason \(String(describing: change.reason), privacy: .public)")
            self?.syncSystemCapsLock()
        }
        sourceObservation = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { InputRuntime.shared.readSelection() }
        }
        readSelection()
    }

    /// Gives the Caps Lock key and lock back when the IME quits, so removing name7 leaves them as macOS has them.
    func stop() {
        capsLockHotKey.unregister()
        systemCapsLock.unmapCapsLockKey()
        if isSelected { systemCapsLock.set(on: false) }
    }

    /// Activation re-reads the selection, which also maps the Caps Lock key again after a restart or a
    /// reconnected keyboard dropped the mapping.
    func activate(_ controller: Name7InputController) {
        activeController = controller
        readSelection()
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

    /// One press or release of the mapped Caps Lock key: the press switches at once.
    func capsLockKey(pressed: Bool, at time: TimeInterval) {
        LongPressMonitor.capsLockKey(pressed: pressed, at: time)
        if pressed { send(.capsLockTap) }
    }

    /// A Caps Lock key that still toggles the lock (keyCode 57) is one name7's mapping does not cover yet,
    /// such as a keyboard connected while name7 is selected: map it now and put the lock back. That press
    /// switches nothing; the next one arrives as F18.
    func unmappedCapsLockKeyPressed() {
        Log.capsLock.notice("unmapped caps lock key; mapping again")
        systemCapsLock.mapCapsLockKey()
        syncSystemCapsLock()
    }

    /// The Caps Lock lock, and with it the key's light, is on exactly while name7 is selected with the
    /// uppercase lock on. Fields that bypass the IME (password fields) then type uppercase too.
    func syncSystemCapsLock() {
        let wanted = isSelected && state.uppercaseLock
        guard systemCapsLock.isOn != wanted else { return }
        systemCapsLock.set(on: wanted)
    }

    private func readSelection() {
        let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let bundleID = source.flatMap { TISGetInputSourceProperty($0, kTISPropertyBundleID) }
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
        let wasSelected = isSelected
        isSelected = bundleID == InputMethodIdentity.bundleIdentifier
        if isSelected {
            systemCapsLock.mapCapsLockKey()
            capsLockHotKey.register()
        } else {
            capsLockHotKey.unregister()
            systemCapsLock.unmapCapsLockKey()
        }
        // Between two other sources the lock is the user's own Caps Lock; name7 only turns its own lock off when leaving.
        if isSelected || wasSelected { syncSystemCapsLock() }
        selectionChanged?()
    }
}
