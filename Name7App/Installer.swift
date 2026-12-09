import AppKit
import Name7Core
import Observation

struct InstallStatus: Equatable {
    var bundleInstalled = false
    var registered = false
    var enabled = false
    var listed = false
    var selected = false
    var capsLockRomanSwitchOn = false

    /// Enabled in TIS but left out of the input menu until the user allows it.
    var awaitsApproval: Bool { enabled && !listed }

    /// The first install step that a fresh read does not confirm.
    var failure: String? {
        if !bundleInstalled { return "입력기 파일을 복사하지 못했습니다." }
        if !registered { return "입력 소스 등록이 확인되지 않습니다." }
        if awaitsApproval { return "macOS의 허용을 기다리는 중입니다. 시스템 설정에 뜬 'name7을(를) 활성화하도록 허용하겠습니까?'에서 허용을 누르세요." }
        if !listed { return "입력 소스를 켜지 못했습니다." }
        if !selected { return "name7을 선택하지 못했습니다. 입력 메뉴에서 name7을 고르세요." }
        return nil
    }
}

enum InstallError: LocalizedError {
    case embeddedBundleMissing
    case inputModeMissing
    case inputSource(action: String, output: String)

    var errorDescription: String? {
        switch self {
        case .embeddedBundleMissing: "앱 안에 입력기(Name7InputMethod.app)가 없습니다. 앱을 다시 빌드하세요."
        case .inputModeMissing: "등록한 입력 소스를 찾지 못했습니다."
        case let .inputSource(action, output): "입력 소스 \(action)에 실패했습니다 (OSStatus \(output))."
        }
    }
}

@MainActor
@Observable
final class Installer {
    private(set) var status = InstallStatus()
    private(set) var message: String?
    private var currentSourceID = ""
    private var waitingForApproval = false

    private let fileManager = FileManager.default
    private let installedURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Input Methods/Name7InputMethod.app", directoryHint: .isDirectory)
    private let embeddedURL = Bundle.main.url(forResource: "Name7InputMethod", withExtension: "app")
    private let previousSourceKey = "previousInputSourceID"

    init() {
        refresh()
    }

    func refresh() {
        do {
            let output = try run(.status)
            let sources = try JSONDecoder().decode(InputSourceCommand.Status.self, from: Data(output.utf8))
            status = InstallStatus(
                bundleInstalled: fileManager.fileExists(atPath: installedURL.path),
                registered: sources.registered,
                enabled: sources.enabled,
                listed: sources.listed,
                // A selection macOS has not listed falls back to another source.
                selected: sources.selected && sources.listed,
                capsLockRomanSwitchOn: Self.isCapsLockRomanSwitchOn
            )
            currentSourceID = sources.currentSourceID
        } catch {
            message = error.localizedDescription
        }
        if waitingForApproval, status.listed {
            waitingForApproval = false
            finishInstall()
        }
    }

    func install() {
        refresh()
        do {
            guard let embeddedURL else { throw InstallError.embeddedBundleMissing }
            let plan = InstallPlan(
                registered: status.registered,
                enabled: status.listed,
                selected: status.selected,
                bundleInstalled: status.bundleInstalled,
                bundleVersionMatches: status.bundleInstalled
                    && fileManager.contentsEqual(atPath: embeddedURL.path, andPath: installedURL.path)
            )
            for step in plan.steps {
                switch step {
                case .copy:
                    try copyBundle(from: embeddedURL)
                    terminateRunningInputMethod()
                case .register: try run(.register, installedURL.path)
                case .enable:
                    try run(.enable)
                    refresh()
                    if !status.listed {
                        if status.awaitsApproval {
                            waitingForApproval = true
                            openInputSourceSettings()
                        }
                        message = status.failure
                        return
                    }
                case .select: break
                }
            }
            if plan.steps.isEmpty {
                message = "이미 설치되어 있습니다."
                return
            }
            finishInstall()
        } catch {
            message = error.localizedDescription
            refresh()
        }
    }

    /// Selects name7 once macOS lists it, then reports what a fresh read shows.
    private func finishInstall() {
        do {
            if !status.selected {
                if currentSourceID != InputMethodIdentity.inputModeIdentifier, !currentSourceID.isEmpty {
                    UserDefaults.standard.set(currentSourceID, forKey: previousSourceKey)
                }
                try run(.select)
            }
            refresh()
            message = status.failure ?? "설치했습니다."
        } catch {
            message = error.localizedDescription
            refresh()
        }
    }

    func remove() {
        waitingForApproval = false
        do {
            if currentSourceID == InputMethodIdentity.inputModeIdentifier,
               let previous = UserDefaults.standard.string(forKey: previousSourceKey) {
                try run(.select, previous)
            }
            try run(.disable)
            terminateRunningInputMethod()
            if fileManager.fileExists(atPath: installedURL.path) {
                try fileManager.removeItem(at: installedURL)
            }
            refresh()
            message = status.listed || status.selected ? "제거했지만 입력 메뉴에 name7이 남아 있습니다." : "제거했습니다."
        } catch {
            message = error.localizedDescription
            refresh()
        }
    }

    func openInputSourceSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    @discardableResult
    private func run(_ command: InputSourceCommand, _ arguments: String...) throws -> String {
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [InputSourceCommand.flag, command.rawValue] + arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            if output == InputSourceCommand.missingSourceOutput { throw InstallError.inputModeMissing }
            throw InstallError.inputSource(action: Self.actionName(command), output: output)
        }
        return output
    }

    private static func actionName(_ command: InputSourceCommand) -> String {
        switch command {
        case .status: "상태 확인"
        case .register: "등록"
        case .enable: "켜기"
        case .select: "선택"
        case .disable: "끄기"
        }
    }

    /// The system option "Caps Lock 키로 ABC 입력 소스 전환". macOS treats a
    /// missing value as on.
    private static var isCapsLockRomanSwitchOn: Bool {
        let key = "TISRomanSwitchState" as CFString
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let value = CFPreferencesCopyAppValue(key, kCFPreferencesAnyApplication) as? NSNumber
        return (value?.intValue ?? 1) != 0
    }

    private func copyBundle(from embeddedURL: URL) throws {
        let directory = installedURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = try fileManager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: directory, create: true
        )
        let stagedURL = staging.appending(path: installedURL.lastPathComponent, directoryHint: .isDirectory)
        try fileManager.copyItem(at: embeddedURL, to: stagedURL)
        if fileManager.fileExists(atPath: installedURL.path) {
            _ = try fileManager.replaceItemAt(installedURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: installedURL)
        }
        try? fileManager.removeItem(at: staging)
    }

    private func terminateRunningInputMethod() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: InputMethodIdentity.bundleIdentifier) {
            if !app.terminate() {
                app.forceTerminate()
            }
        }
    }
}
