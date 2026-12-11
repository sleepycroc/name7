import AppKit
import Carbon
import CoreGraphics
import Name7Core

/// The single per-process owner of the shared input state, the active controller and name7's menu,
/// the menu of its menu bar item.
@MainActor
final class InputRuntime {
    static let shared = InputRuntime()

    let state = SharedInputState(defaults: .standard)
    weak var activeController: Name7InputController?
    let menu = NSMenu()

    /// True while the long-press monitor sees the Caps Lock key down. The indicator waits for the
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

    /// The keyboards' Caps Lock delay override from before name7 turned the delay off, kept in the defaults
    /// so an IME restart while name7 is selected (a reinstall) still restores the user's own value.
    private static let delayBeforeName7Key = "capsLockDelayOverrideBeforeName7"

    private let systemCapsLock = SystemCapsLock()
    private var capsLockPresses = CapsLockPressFilter()
    private var stateObservation: ObservationToken?
    private var sourceObservation: NSObjectProtocol?

    func start() {
        stateObservation = state.addObserver { change in
            Log.capsLock.notice("mode \(change.mode.rawValue, privacy: .public) reason \(String(describing: change.reason), privacy: .public)")
        }
        sourceObservation = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { InputRuntime.shared.readSelection() }
        }
        readSelection()
        releaseSystemCapsLock()
    }

    /// Hands the Caps Lock delay back when the IME quits, so removing name7 leaves the system default.
    func stop() {
        updateCapsLockDelay(off: false)
    }

    /// Activation re-reads the selection, which also turns the delay off again after a restart or a
    /// reconnected keyboard dropped the override.
    func activate(_ controller: Name7InputController) {
        activeController = controller
        readSelection()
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

    private func readSelection() {
        let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let bundleID = source.flatMap { TISGetInputSourceProperty($0, kTISPropertyBundleID) }
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
        isSelected = bundleID == InputMethodIdentity.bundleIdentifier
        updateCapsLockDelay(off: isSelected)
        selectionChanged?()
    }

    /// The macOS Caps Lock delay ignores presses shorter than about 90 ms, and with name7 every tap is a
    /// press that turns the lock on, so fast taps never reached the IME. The delay is off while name7 is
    /// selected and back to its previous value otherwise.
    private func updateCapsLockDelay(off: Bool) {
        let defaults = UserDefaults.standard
        if off {
            if defaults.object(forKey: Self.delayBeforeName7Key) == nil {
                let previous = systemCapsLock.delayOverride ?? SystemCapsLock.systemDelay
                defaults.set(previous, forKey: Self.delayBeforeName7Key)
                Log.capsLock.notice("caps lock delay off (was \(previous, privacy: .public))")
            }
            systemCapsLock.setDelayOverride(0)
        } else if let previous = defaults.object(forKey: Self.delayBeforeName7Key) as? Int {
            systemCapsLock.setDelayOverride(previous)
            defaults.removeObject(forKey: Self.delayBeforeName7Key)
            Log.capsLock.notice("caps lock delay restored to \(previous, privacy: .public)")
        }
    }

    /// Turns the system lock off when something other than a tap turned it on.
    func releaseSystemCapsLock() {
        guard systemCapsLock.isOn else { return }
        systemCapsLock.turnOff()
        Log.capsLock.notice("system lock released")
    }
}
