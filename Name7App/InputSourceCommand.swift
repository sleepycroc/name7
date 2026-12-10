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
/// macOS 26 lists a user-level input method in the menu-bar input menu only
/// after the user adds it in System Settings, and TIS reads the same before and
/// after (enabled, even current), so `status` reports only what TIS can confirm.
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
        var currentSourceID: String
        var selectableSourceIDs: [String]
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
            let identifiers = Set(all.compactMap(Self.identifier))
            let registered = identifiers.contains(InputMethodIdentity.bundleIdentifier)
                && identifiers.contains(InputMethodIdentity.inputModeIdentifier)
            let currentSourceID = TISCopyCurrentKeyboardInputSource().flatMap { Self.identifier(of: $0.takeRetainedValue()) } ?? ""
            let status = Status(
                registered: registered,
                enabled: registered && all.allSatisfy { Self.isEnabled($0) != Self.isLeftover($0) },
                currentSourceID: currentSourceID,
                selectableSourceIDs: Self.selectableKeyboardSources()
                    .compactMap(Self.identifier)
                    .filter { !$0.hasPrefix(InputMethodIdentity.bundleIdentifier) }
            )
            guard let json = try? JSONEncoder().encode(status) else { return 1 }
            FileHandle.standardOutput.write(json)
            return 0
        case .register:
            guard let path = arguments.first else { return 1 }
            return Self.report(TISRegisterInputSource(URL(fileURLWithPath: path) as CFURL))
        case .enable:
            // The input method only stays enabled when its mode is enabled first. Leftover modes are
            // turned off so the input menu lists name7 once.
            guard let mode = Self.source(InputMethodIdentity.inputModeIdentifier) else { return Self.reportMissingSource() }
            let ours = Self.ours(includeAllInstalled: true)
            let method = ours.filter { Self.identifier(of: $0) == InputMethodIdentity.bundleIdentifier }
            let disabled = ([mode] + method).filter { !Self.isEnabled($0) }
            let leftovers = ours.filter { Self.isLeftover($0) && Self.isEnabled($0) }
            guard !disabled.isEmpty || !leftovers.isEmpty else { return 0 }
            return Self.afterChange(kTISNotifyEnabledKeyboardInputSourcesChanged) {
                for source in disabled {
                    let result = TISEnableInputSource(source)
                    guard result == noErr else { return result }
                }
                for source in leftovers {
                    let result = TISDisableInputSource(source)
                    guard result == noErr else { return result }
                }
                return noErr
            }
        case .select:
            guard let identifier = arguments.first else { return 1 }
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

    /// A source of name7 other than the method and its one mode, such as the per-language modes of #34.
    private static func isLeftover(_ source: TISInputSource) -> Bool {
        guard let identifier = identifier(of: source) else { return false }
        return identifier != InputMethodIdentity.bundleIdentifier && identifier != InputMethodIdentity.inputModeIdentifier
    }

    private static func selectableKeyboardSources() -> [TISInputSource] {
        let filter = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
        ] as CFDictionary
        return TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] ?? []
    }

    private static func source(_ identifier: String) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: identifier] as CFDictionary
        return (TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource])?.first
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
