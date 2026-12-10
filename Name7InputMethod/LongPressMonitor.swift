import AppKit
import IOKit.hid
import Name7Core

/// The opt-in long-press uppercase lock. While the menu option is on and Input Monitoring is
/// granted, an IOHIDManager reports Caps Lock press and release times, and a long press sends
/// `.capsLockLongPress`. With the option off no IOHID access call runs, so no prompt appears.
/// With the option on but access missing (a rebuild changes the ad-hoc signature and macOS drops
/// the grant), the item says so and opens the Input Monitoring settings; access is checked again
/// whenever the user switches apps, so the monitor starts once the grant is back.
@MainActor
final class LongPressMonitor: NSObject {
    static let enabledKey = "longPressUppercaseLock"
    private static var shared: LongPressMonitor?
    private static let title = "길게 눌러 대문자 고정"
    private static let missingAccessTitle = "길게 눌러 대문자 고정 (입력 모니터링 허용 필요)"
    private static let inputMonitoringSettings = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
    )!

    private let runtime: InputRuntime
    private let defaults = UserDefaults.standard
    private let item = NSMenuItem(title: LongPressMonitor.title, action: #selector(toggleOption(_:)), keyEquivalent: "")
    private var manager: IOHIDManager?
    private var classifier = CapsPressClassifier()
    private var accessMissing = false
    private var appActivationObserver: NSObjectProtocol?

    static func start(runtime: InputRuntime) {
        let monitor = LongPressMonitor(runtime: runtime)
        shared = monitor
        monitor.item.target = monitor
        runtime.menu.addItem(monitor.item)
        monitor.applyOption()
        monitor.appActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { LongPressMonitor.shared?.applyOption() }
        }
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
    }

    private var isEnabled: Bool {
        get { defaults.bool(forKey: Self.enabledKey) }
        set { defaults.set(newValue, forKey: Self.enabledKey) }
    }

    @objc private func toggleOption(_ sender: NSMenuItem) {
        if isEnabled {
            applyOption()
            if accessMissing {
                Log.capsLock.notice("opening Input Monitoring settings")
                NSWorkspace.shared.open(Self.inputMonitoringSettings)
                return
            }
        }
        isEnabled.toggle()
        Log.capsLock.notice("long press option \(self.isEnabled ? "on" : "off", privacy: .public)")
        guard isEnabled else {
            applyOption()
            return
        }
        item.state = .on
        Log.capsLock.notice("IOHIDRequestAccess(ListenEvent)")
        Task.detached {
            let granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            await MainActor.run { LongPressMonitor.shared?.accessRequested(granted: granted) }
        }
    }

    private func accessRequested(granted: Bool) {
        Log.capsLock.notice("IOHIDRequestAccess granted=\(granted, privacy: .public)")
        applyOption()
    }

    /// Starts or stops the manager to match the option and the current access, and shows a missing grant.
    private func applyOption() {
        item.state = isEnabled ? .on : .off
        guard isEnabled else {
            stopManager()
            showAccessMissing(false)
            Log.capsLock.notice("long press option off; HID untouched")
            return
        }
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        let granted = access == kIOHIDAccessTypeGranted
        Log.capsLock.notice("IOHIDCheckAccess(ListenEvent) = \(access.rawValue, privacy: .public)")
        showAccessMissing(!granted)
        if granted {
            if manager == nil { startManager() }
        } else {
            stopManager()
        }
    }

    private func showAccessMissing(_ missing: Bool) {
        accessMissing = missing
        item.title = missing ? Self.missingAccessTitle : Self.title
    }

    private func startManager() {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey: kHIDUsage_GD_Keyboard,
        ] as CFDictionary)
        IOHIDManagerSetInputValueMatching(manager, [
            kIOHIDElementUsagePageKey: kHIDPage_KeyboardOrKeypad,
            kIOHIDElementUsageKey: kHIDUsage_KeyboardCapsLock,
        ] as CFDictionary)
        IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
            let pressed = IOHIDValueGetIntegerValue(value) != 0
            let time = LongPressMonitor.seconds(fromMachTime: IOHIDValueGetTimeStamp(value))
            DispatchQueue.main.async {
                LongPressMonitor.shared?.capsLockChanged(pressed: pressed, at: time)
            }
        }, nil)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            Log.capsLock.error("IOHIDManagerOpen failed: \(result, privacy: .public)")
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            return
        }
        self.manager = manager
        Log.capsLock.notice("long press monitor started")
    }

    private func stopManager() {
        guard let manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = nil
        classifier = CapsPressClassifier()
        runtime.capsLockHeld = false
        Log.capsLock.notice("long press monitor stopped")
    }

    /// The long press happens once the hold reaches the threshold while the key is still down, so its
    /// switch and popup come then; a release before that ends a tap. While the key is down the
    /// indicator holds back the tap's display, so a press that becomes a long press never shows the
    /// language it undoes.
    private func capsLockChanged(pressed: Bool, at time: TimeInterval) {
        guard !pressed else {
            classifier.press(at: time)
            runtime.capsLockHeld = true
            Log.capsLock.notice("hid press")
            DispatchQueue.main.asyncAfter(deadline: .now() + classifier.threshold) {
                MainActor.assumeIsolated { LongPressMonitor.shared?.thresholdReached(ofPressAt: time) }
            }
            return
        }
        let press = classifier.release(at: time)
        Log.capsLock.notice("hid release \(String(describing: press), privacy: .public)")
        if press == .longPress {
            runtime.send(.capsLockLongPress)
        }
        runtime.capsLockHeld = false
    }

    private func thresholdReached(ofPressAt time: TimeInterval) {
        guard classifier.reachedThreshold(ofPressAt: time) else { return }
        Log.capsLock.notice("hid hold reached the threshold")
        runtime.send(.capsLockLongPress)
    }

    private nonisolated static func seconds(fromMachTime time: UInt64) -> TimeInterval {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(time) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }
}
