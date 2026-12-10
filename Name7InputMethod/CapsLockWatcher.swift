import Carbon
import Foundation
import Name7Core

/// Keeps the system Caps Lock lock off where the IME never sees the key. macOS bypasses input
/// methods under secure event input (password fields), so a tap there turns the lock on and the
/// field gets uppercase letters. A main-queue timer reads the lock every 50 ms through the
/// IOHIDSystem parameter connection (no permission prompt) and turns it off whenever
/// `CapsLockWatchPolicy` says name7 is the selected input source. The current source is read only
/// while the lock is on, and on every selection change. The watcher never changes the language
/// mode: it cannot tell which field the press was meant for.
@MainActor
final class CapsLockWatcher {
    private static var shared: CapsLockWatcher?
    private static let interval: DispatchTimeInterval = .milliseconds(50)

    private let systemCapsLock = SystemCapsLock()
    private let timer = DispatchSource.makeTimerSource(queue: .main)
    private var policy = CapsLockWatchPolicy()
    private var sourceObserver: NSObjectProtocol?

    static func start() {
        let watcher = CapsLockWatcher()
        shared = watcher
        watcher.sourceChanged()
        watcher.sourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { CapsLockWatcher.shared?.sourceChanged() }
        }
        watcher.timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(10))
        watcher.timer.setEventHandler {
            MainActor.assumeIsolated { CapsLockWatcher.shared?.tick() }
        }
        watcher.timer.resume()
        Log.capsLock.notice("lock watcher started")
    }

    private func sourceChanged() {
        policy.observeSource(name7IsCurrent: Self.name7IsCurrent(), secureInput: IsSecureEventInputEnabled())
    }

    private func tick() {
        guard systemCapsLock.isOn else { return }
        let secureInput = IsSecureEventInputEnabled()
        guard policy.shouldRelease(lockOn: true, name7IsCurrent: Self.name7IsCurrent(), secureInput: secureInput) else { return }
        systemCapsLock.turnOff()
        Log.capsLock.notice("watcher released system lock secure=\(secureInput, privacy: .public)")
    }

    private static func name7IsCurrent() -> Bool {
        let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        guard let value = TISGetInputSourceProperty(source, kTISPropertyBundleID) else { return false }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String == InputMethodIdentity.bundleIdentifier
    }
}
