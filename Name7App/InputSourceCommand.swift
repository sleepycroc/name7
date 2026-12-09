import Carbon
import Foundation
import Name7Core

/// One Text Input Sources call, run in a short-lived child process of this app
/// (`name7 --input-source <command>`). A process that was running while our
/// input source got registered keeps seeing the input method as disabled, and
/// its `TISSelectInputSource` fails with `paramErr`; a process started
/// afterwards sees the real state. So every TIS call gets a fresh process.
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
        var selected: Bool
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
            let status = Status(
                registered: !all.isEmpty,
                enabled: !all.isEmpty && all.allSatisfy(Self.isEnabled),
                selected: Self.isInputModeSelected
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
            for source in [mode] + method where !Self.isEnabled(source) {
                let result = TISEnableInputSource(source)
                guard result == noErr else { return Self.report(result) }
            }
            return 0
        case .select:
            guard let mode = Self.inputMode() else { return Self.reportMissingSource() }
            return Self.report(TISSelectInputSource(mode))
        case .disable:
            for source in Self.ours(includeAllInstalled: true) where Self.isEnabled(source) {
                let result = TISDisableInputSource(source)
                guard result == noErr else { return Self.report(result) }
            }
            return 0
        }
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
        ours(includeAllInstalled: true).first { identifier(of: $0) == InputMethodIdentity.inputModeIdentifier }
    }

    private static var isInputModeSelected: Bool {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return false }
        return identifier(of: current) == InputMethodIdentity.inputModeIdentifier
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
