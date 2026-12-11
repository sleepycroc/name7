import AppKit
import Name7Core

/// The opt-in long-press uppercase lock. The Caps Lock hot key reports every press and release of the
/// mapped Caps Lock key (F18), and while the menu option is on a press held for the threshold sends
/// `.capsLockLongPress`. No permission is involved. The option and the threshold are settings, shared
/// with the name7 app.
@MainActor
final class LongPressMonitor: NSObject {
    private static var shared: LongPressMonitor?
    private static let title = "길게 눌러 대문자 고정"

    private let runtime: InputRuntime
    private let item = NSMenuItem(title: LongPressMonitor.title, action: #selector(toggleOption(_:)), keyEquivalent: "")
    private var classifier: CapsPressClassifier

    static func start(runtime: InputRuntime) {
        let monitor = LongPressMonitor(runtime: runtime)
        shared = monitor
        monitor.item.target = monitor
        monitor.item.state = monitor.isEnabled ? .on : .off
        runtime.menu.addItem(monitor.item)
        runtime.observeSettings { [weak monitor] in monitor?.apply($0) }
    }

    /// One press or release of the mapped Caps Lock key, with its event timestamp.
    static func capsLockKey(pressed: Bool, at time: TimeInterval) {
        Log.capsLock.notice("caps key \(pressed ? "press" : "release", privacy: .public)")
        shared?.capsLockChanged(pressed: pressed, at: time)
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
        classifier = CapsPressClassifier(threshold: runtime.settings.longPressThreshold)
    }

    private var isEnabled: Bool { runtime.settings.longPressUppercaseLock }

    @objc private func toggleOption(_ sender: NSMenuItem) {
        var settings = runtime.settings
        settings.longPressUppercaseLock.toggle()
        Log.capsLock.notice("long press option \(settings.longPressUppercaseLock ? "on" : "off", privacy: .public)")
        runtime.save(settings)
    }

    /// Turning the option off or changing the threshold drops an open press.
    private func apply(_ settings: Settings) {
        item.state = settings.longPressUppercaseLock ? .on : .off
        guard !settings.longPressUppercaseLock || classifier.threshold != settings.longPressThreshold else { return }
        classifier = CapsPressClassifier(threshold: settings.longPressThreshold)
        runtime.capsLockHeld = false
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

    private func thresholdReached(ofPressAt time: TimeInterval) {
        guard classifier.reachedThreshold(ofPressAt: time) else { return }
        Log.capsLock.notice("caps key hold reached the threshold")
        runtime.send(.capsLockLongPress)
    }
}
