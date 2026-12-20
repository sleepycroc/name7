import Foundation
import IOKit
import IOKit.hid
import IOKit.hidsystem
import Name7Core

/// The system Caps Lock lock (and its light) and the keyboards' Caps Lock key mapping, set through the
/// IOHIDSystem parameter connection and the HID event system's keyboard services, neither of which
/// needs a permission prompt.
struct SystemCapsLock {
    private static let mappingKey = "UserKeyMapping"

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

    func set(on: Bool) {
        let result = IOHIDSetModifierLockState(connection, Int32(kIOHIDCapsLockState), on)
        if result != KERN_SUCCESS {
            Log.capsLock.error("IOHIDSetModifierLockState(\(on, privacy: .public)) failed: \(result, privacy: .public)")
        }
    }

    /// Adds name7's Caps Lock -> F18 entry to every keyboard; a keyboard whose Caps Lock the user
    /// already maps keeps that mapping. Returns how many keyboards were skipped that way or because their
    /// mapping list could not be read.
    @discardableResult
    func mapCapsLockKey() -> Int {
        var skipped = 0
        forEachKeyboard { keyboard in
            guard let mappings = mappings(of: keyboard) else {
                skipped += 1
                return
            }
            guard let mapped = CapsLockKeyMapping.adding(to: mappings) else {
                Log.capsLock.notice("caps lock key already mapped by the user; left alone")
                skipped += 1
                return
            }
            if mapped != mappings { setMappings(mapped, of: keyboard) }
        }
        return skipped
    }

    /// Removes name7's entry from every keyboard, keeping the user's own entries.
    func unmapCapsLockKey() {
        forEachKeyboard { keyboard in
            guard let mappings = mappings(of: keyboard) else { return }
            let unmapped = CapsLockKeyMapping.removing(from: mappings)
            if unmapped != mappings { setMappings(unmapped, of: keyboard) }
        }
    }

    /// The keyboard's current entries; nil when one cannot be read as usages, so a rewrite never drops it.
    private func mappings(of keyboard: IOHIDServiceClient) -> [CapsLockKeyMapping.Entry]? {
        guard let value = IOHIDServiceClientCopyProperty(keyboard, Self.mappingKey as CFString) else { return [] }
        guard let mappings = value as? [CapsLockKeyMapping.Entry] else {
            Log.capsLock.error("UserKeyMapping has entries name7 cannot read; keyboard left alone")
            return nil
        }
        return mappings
    }

    private func setMappings(_ mappings: [CapsLockKeyMapping.Entry], of keyboard: IOHIDServiceClient) {
        if !IOHIDServiceClientSetProperty(keyboard, Self.mappingKey as CFString, mappings as CFArray) {
            Log.capsLock.error("UserKeyMapping write failed")
        }
    }

    /// Runs `body` on every keyboard service through a client made for this call. A client kept from an
    /// earlier call can no longer write `UserKeyMapping` once the Mac has slept (#50), and keyboard services
    /// stay valid only as long as the client that copied them.
    private func forEachKeyboard(_ body: (IOHIDServiceClient) -> Void) {
        let eventSystem = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        withExtendedLifetime(eventSystem) {
            let services = IOHIDEventSystemClientCopyServices(eventSystem) as? [IOHIDServiceClient] ?? []
            for keyboard in services
            where IOHIDServiceClientConformsTo(keyboard, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0 {
                body(keyboard)
            }
        }
    }
}
