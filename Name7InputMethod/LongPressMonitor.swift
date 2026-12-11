import AppKit
import CoreGraphics
import Name7Core

/// The opt-in long-press uppercase lock. The controller reports every press and release of the mapped
/// Caps Lock key (F18), and while the menu option is on a press held for the threshold sends
/// `.capsLockLongPress`. Ordinary key events need no permission.
@MainActor
final class LongPressMonitor: NSObject {
    static let enabledKey = "longPressUppercaseLock"
    private static var shared: LongPressMonitor?
    private static let title = "길게 눌러 대문자 고정"

    private let runtime: InputRuntime
    private let defaults = UserDefaults.standard
    private let item = NSMenuItem(title: LongPressMonitor.title, action: #selector(toggleOption(_:)), keyEquivalent: "")
    private var classifier = CapsPressClassifier()

    static func start(runtime: InputRuntime) {
        let monitor = LongPressMonitor(runtime: runtime)
        shared = monitor
        monitor.item.target = monitor
        monitor.item.state = monitor.isEnabled ? .on : .off
        runtime.menu.addItem(monitor.item)
    }

    /// One press or release of the mapped Caps Lock key, with its event timestamp.
    static func capsLockKey(pressed: Bool, at time: TimeInterval) {
        Log.capsLock.notice("caps key \(pressed ? "press" : "release", privacy: .public)")
        shared?.capsLockChanged(pressed: pressed, at: time)
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
    }

    private var isEnabled: Bool {
        get { defaults.bool(forKey: Self.enabledKey) }
        set { defaults.set(newValue, forKey: Self.enabledKey) }
    }

    @objc private func toggleOption(_ sender: NSMenuItem) {
        isEnabled.toggle()
        item.state = isEnabled ? .on : .off
        Log.capsLock.notice("long press option \(self.isEnabled ? "on" : "off", privacy: .public)")
        if !isEnabled {
            classifier = CapsPressClassifier()
            runtime.capsLockHeld = false
        }
    }

    /// The long press happens once the hold reaches the threshold while the key is still down, so its
    /// switch and popup come then; a release before that ends a tap. While the key is down the
    /// indicator holds back the tap's display, so a press that becomes a long press never shows the
    /// language it undoes.
    private func capsLockChanged(pressed: Bool, at time: TimeInterval) {
        guard isEnabled else { return }
        guard !pressed else {
            classifier.press(at: time)
            runtime.capsLockHeld = true
            DispatchQueue.main.asyncAfter(deadline: .now() + classifier.threshold) {
                MainActor.assumeIsolated { LongPressMonitor.shared?.thresholdReached(ofPressAt: time) }
            }
            return
        }
        if classifier.release(at: time) == .longPress {
            runtime.send(.capsLockLongPress)
        }
        runtime.capsLockHeld = false
    }

    /// The key state read here confirms the key is still down, so a release whose key-up never reached
    /// the IME ends the press as a tap instead of turning it into a long press.
    private func thresholdReached(ofPressAt time: TimeInterval) {
        let isDown = CGEventSource.keyState(.hidSystemState, key: CGKeyCode(CapsLockKeyMapping.f18KeyCode))
        guard classifier.reachedThreshold(ofPressAt: time) else { return }
        guard isDown else {
            Log.capsLock.notice("caps key up at the threshold without a release event")
            runtime.capsLockHeld = false
            return
        }
        Log.capsLock.notice("caps key hold reached the threshold")
        runtime.send(.capsLockLongPress)
    }
}
