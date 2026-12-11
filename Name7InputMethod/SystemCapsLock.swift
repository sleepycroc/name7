import Foundation
import IOKit
import IOKit.hid
import IOKit.hidsystem

/// The system Caps Lock lock and the keyboards' own Caps Lock handling, set through the IOHIDSystem
/// parameter connection and the HID event system's keyboard services, neither of which needs a
/// permission prompt.
struct SystemCapsLock {
    /// macOS reports a lock change made through IOKit as a `flagsChanged` event with this key code.
    static let resetKeyCode: UInt16 = 255
    /// The `CapsLockDelayOverride` value that hands the activation delay back to the system.
    static let systemDelay = -1

    private static let delayKey = "CapsLockDelayOverride"
    private static let keyboardLockKey = "HIDCapsLockState"

    private let connection: io_connect_t
    /// Keyboard services stay valid only as long as the client that copied them.
    private let eventSystem = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)

    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        let result = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection)
        if result != KERN_SUCCESS {
            Log.capsLock.error("IOServiceOpen(IOHIDSystem) failed: \(result, privacy: .public)")
        }
        self.connection = connection
    }

    var isOn: Bool {
        var state = false
        let result = IOHIDGetModifierLockState(connection, Int32(kIOHIDCapsLockState), &state)
        if result != KERN_SUCCESS {
            Log.capsLock.error("IOHIDGetModifierLockState failed: \(result, privacy: .public)")
        }
        return state
    }

    /// Turns the lock off in the system and in every keyboard. A keyboard keeps its own Caps Lock state,
    /// and when the system reset lands after the key is already up, that state stays on and the next
    /// press turns the lock on without any `flagsChanged` event.
    func turnOff() {
        let result = IOHIDSetModifierLockState(connection, Int32(kIOHIDCapsLockState), false)
        if result != KERN_SUCCESS {
            Log.capsLock.error("IOHIDSetModifierLockState(off) failed: \(result, privacy: .public)")
        }
        for keyboard in keyboards() where !IOHIDServiceClientSetProperty(keyboard, Self.keyboardLockKey as CFString, kCFBooleanFalse) {
            Log.capsLock.error("HIDCapsLockState(off) failed")
        }
    }

    /// The keyboards' Caps Lock activation delay override in milliseconds, nil while the system default applies.
    var delayOverride: Int? {
        keyboards().lazy.compactMap { IOHIDServiceClientCopyProperty($0, Self.delayKey as CFString) as? Int }.first
    }

    /// Sets the activation delay override on every keyboard; `systemDelay` restores the system default.
    func setDelayOverride(_ milliseconds: Int) {
        for keyboard in keyboards() where !IOHIDServiceClientSetProperty(keyboard, Self.delayKey as CFString, milliseconds as CFNumber) {
            Log.capsLock.error("CapsLockDelayOverride(\(milliseconds, privacy: .public)) failed")
        }
    }

    private func keyboards() -> [IOHIDServiceClient] {
        let services = IOHIDEventSystemClientCopyServices(eventSystem) as? [IOHIDServiceClient] ?? []
        return services.filter {
            IOHIDServiceClientConformsTo($0, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0
        }
    }
}
