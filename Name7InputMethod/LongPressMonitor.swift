import AppKit
import IOKit.hid
import Name7Core

/// The opt-in long-press uppercase lock. While the menu option is on and Input Monitoring is
/// granted, an IOHIDManager reports Caps Lock press and release times, and a long press sends
/// `.capsLockLongPress`. With the option off no IOHID access call runs, so no prompt appears.
@MainActor
final class LongPressMonitor: NSObject {
    static let enabledKey = "longPressUppercaseLock"
    private static var shared: LongPressMonitor?

    private let runtime: InputRuntime
    private let defaults = UserDefaults.standard
    private let item = NSMenuItem(
        title: "길게 눌러 대문자 고정", action: #selector(Name7InputController.toggleLongPressUppercaseLock(_:)), keyEquivalent: ""
    )
    private var manager: IOHIDManager?
    private var classifier = CapsPressClassifier()

    static func start(runtime: InputRuntime) {
        let monitor = LongPressMonitor(runtime: runtime)
        shared = monitor
        runtime.menu.addItem(monitor.item)
        monitor.applyOption()
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
    }

    private var isEnabled: Bool {
        get { defaults.bool(forKey: Self.enabledKey) }
        set { defaults.set(newValue, forKey: Self.enabledKey) }
    }

    fileprivate static func toggle() {
        shared?.toggle()
    }

    private func toggle() {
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

    private func applyOption() {
        item.state = isEnabled ? .on : .off
        guard isEnabled else {
            stopManager()
            Log.capsLock.notice("long press option off; HID untouched")
            return
        }
        guard manager == nil else { return }
        let access = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        Log.capsLock.notice("IOHIDCheckAccess(ListenEvent) = \(access.rawValue, privacy: .public)")
        guard access == kIOHIDAccessTypeGranted else { return }
        startManager()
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
        Log.capsLock.notice("long press monitor stopped")
    }

    private func capsLockChanged(pressed: Bool, at time: TimeInterval) {
        guard !pressed else {
            classifier.press(at: time)
            return
        }
        let press = classifier.release(at: time)
        Log.capsLock.notice("hid release \(String(describing: press), privacy: .public)")
        guard press == .longPress else { return }
        runtime.send(.capsLockLongPress)
    }

    private nonisolated static func seconds(fromMachTime time: UInt64) -> TimeInterval {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(time) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }
}

extension Name7InputController {
    /// InputMethodKit sends input menu selectors to the controller, with a command dictionary as sender.
    @objc func toggleLongPressUppercaseLock(_ sender: Any?) {
        LongPressMonitor.toggle()
    }
}
