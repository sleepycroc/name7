import IOKit
import IOKit.hidsystem

/// The system Caps Lock lock, set through the IOHIDSystem parameter connection,
/// which needs no permission prompt.
struct SystemCapsLock {
    /// macOS reports a lock change made through IOKit as a `flagsChanged` event with this key code.
    static let resetKeyCode: UInt16 = 255

    private let connection: io_connect_t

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

    func turnOff() {
        let result = IOHIDSetModifierLockState(connection, Int32(kIOHIDCapsLockState), false)
        if result != KERN_SUCCESS {
            Log.capsLock.error("IOHIDSetModifierLockState(off) failed: \(result, privacy: .public)")
        }
    }
}
