import Carbon
import Foundation
import Name7Core
import os

/// One Text Input Sources call, run in a short-lived child process of this app
/// (`name7 --input-source <command>`). A process that was running while our
/// input source got registered keeps seeing the input method as disabled, and
/// its `TISSelectInputSource` fails with `paramErr`; a process started
/// afterwards sees the real state. So every TIS call gets a fresh process.
///
/// macOS 26 lists a third-party input source in the menu-bar input menu only
/// after the user allows it in System Settings ("'name7'이(가) name7을(를)
/// 활성화하도록 허용하겠습니까?"). Until then TIS still reports the source as
/// enabled and even selected, so `status` reads the list the input menu is
/// drawn from (`AppleEnabledInputSources` in `com.apple.HIToolbox`) as well.
enum InputSourceCommand: String {
    case status
    case register
    case enable
    case select
    case disable

    static let flag = "--input-source"
    static let missingSourceOutput = "missing"

    struct Status: Codable {
        var registered: Bool
        var enabled: Bool
        /// Shown in the input menu: macOS keeps the input method and its mode in
        /// the enabled list, which happens only once the user allowed it.
        var listed: Bool
        var selected: Bool
        var currentSourceID: String
    }

    static func runIfRequested(_ arguments: [String]) -> Int32? {
        guard arguments.count >= 3, arguments[1] == flag, let command = InputSourceCommand(rawValue: arguments[2]) else {
            return nil
        }
        return command.run(arguments: Array(arguments.dropFirst(3)))
    }

    private func run(arguments: [String]) -> Int32 {
        switch self {
        case .status:
            let all = Self.ours(includeAllInstalled: true)
            let currentSourceID = TISCopyCurrentKeyboardInputSource().flatMap { Self.identifier(of: $0.takeRetainedValue()) } ?? ""
            let status = Status(
                registered: !all.isEmpty,
                enabled: !all.isEmpty && all.allSatisfy(Self.isEnabled),
                listed: Self.isListedInInputMenu,
                selected: currentSourceID == InputMethodIdentity.inputModeIdentifier,
                currentSourceID: currentSourceID
            )
            guard let json = try? JSONEncoder().encode(status) else { return 1 }
            FileHandle.standardOutput.write(json)
            return 0
        case .register:
            guard let path = arguments.first else { return 1 }
            return Self.report(TISRegisterInputSource(URL(fileURLWithPath: path) as CFURL))
        case .enable:
            // The input method only stays enabled when its mode is enabled first.
            guard let mode = Self.inputMode() else { return Self.reportMissingSource() }
            let method = Self.ours(includeAllInstalled: true).filter { Self.identifier(of: $0) != InputMethodIdentity.inputModeIdentifier }
            let disabled = ([mode] + method).filter { !Self.isEnabled($0) }
            guard !disabled.isEmpty else { return 0 }
            return Self.afterChange(kTISNotifyEnabledKeyboardInputSourcesChanged) {
                for source in disabled {
                    let result = TISEnableInputSource(source)
                    guard result == noErr else { return result }
                }
                return noErr
            }
        case .select:
            let identifier = arguments.first ?? InputMethodIdentity.inputModeIdentifier
            guard let source = Self.source(identifier) else { return Self.reportMissingSource() }
            if Self.identifier(of: TISCopyCurrentKeyboardInputSource().takeRetainedValue()) == identifier { return 0 }
            return Self.afterChange(kTISNotifySelectedKeyboardInputSourceChanged) { TISSelectInputSource(source) }
        case .disable:
            let enabled = Self.ours(includeAllInstalled: true).filter(Self.isEnabled)
            guard !enabled.isEmpty else { return 0 }
            return Self.afterChange(kTISNotifyEnabledKeyboardInputSourcesChanged) {
                for source in enabled {
                    let result = TISDisableInputSource(source)
                    guard result == noErr else { return result }
                }
                return noErr
            }
        }
    }

    /// Runs a TIS write and keeps this process alive until the system posts
    /// `notification` (or two seconds pass). A process that exits right after a
    /// select or disable call does not always leave the change in place.
    private static func afterChange(_ notification: CFString, _ change: () -> OSStatus) -> Int32 {
        let changed = OSAllocatedUnfairLock(initialState: false)
        let center = DistributedNotificationCenter.default()
        let observer = center.addObserver(forName: Notification.Name(notification as String), object: nil, queue: nil) { _ in
            changed.withLock { $0 = true }
        }
        defer { center.removeObserver(observer) }
        let result = change()
        guard result == noErr else { return report(result) }
        let deadline = Date(timeIntervalSinceNow: 2)
        while !changed.withLock({ $0 }), Date() < deadline {
            RunLoop.current.run(mode: .default, before: deadline)
        }
        return 0
    }

    private static func report(_ status: OSStatus) -> Int32 {
        guard status != noErr else { return 0 }
        print(status, terminator: "")
        return 1
    }

    private static func reportMissingSource() -> Int32 {
        print(missingSourceOutput, terminator: "")
        return 1
    }

    private static func ours(includeAllInstalled: Bool) -> [TISInputSource] {
        let filter = [kTISPropertyBundleID as String: InputMethodIdentity.bundleIdentifier] as CFDictionary
        return TISCreateInputSourceList(filter, includeAllInstalled)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    private static func inputMode() -> TISInputSource? {
        source(InputMethodIdentity.inputModeIdentifier)
    }

    private static func source(_ identifier: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: identifier] as CFDictionary
        return (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
    }

    private static var isListedInInputMenu: Bool {
        let domain = "com.apple.HIToolbox" as CFString
        CFPreferencesAppSynchronize(domain)
        let entries = CFPreferencesCopyAppValue("AppleEnabledInputSources" as CFString, domain) as? [[String: Any]] ?? []
        let ours = entries.filter { $0["Bundle ID"] as? String == InputMethodIdentity.bundleIdentifier }
        return ours.contains { $0["InputSourceKind"] as? String == "Keyboard Input Method" }
            && ours.contains { $0["Input Mode"] as? String == InputMethodIdentity.inputModeIdentifier }
    }

    private static func identifier(of source: TISInputSource) -> String? {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }

    private static func isEnabled(_ source: TISInputSource) -> Bool {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(value).takeUnretainedValue())
    }
}
