import AppKit
import Name7Core
import Observation

struct InstallStatus: Equatable {
    var bundleInstalled = false
    var registered = false
    var enabled = false
    var capsLockRomanSwitchOn = false

    /// Whether the input menu lists name7 cannot be read without a permission,
    /// so once it is installed the view always shows how to add and pick it.
    var showsMenuGuide: Bool { bundleInstalled && registered }

    var failure: String? {
        switch InstallPlan.unconfirmedStep(bundleInstalled: bundleInstalled, registered: registered, enabled: enabled) {
        case .copy: "입력기 파일을 복사하지 못했습니다."
        case .register: "입력 소스 등록이 확인되지 않습니다."
        case .enable: "입력 소스를 켜지 못했습니다."
        case nil: nil
        }
    }
}

enum InstallError: LocalizedError {
    case embeddedBundleMissing
    case inputModeMissing
    case inputSource(action: String, output: String)
    case capsLockRestore(status: Int32)

    var errorDescription: String? {
        switch self {
        case .embeddedBundleMissing: "앱 안에 입력기(Name7InputMethod.app)가 없습니다. 앱을 다시 빌드하세요."
        case let .capsLockRestore(status): "Caps Lock을 되돌리지 못했습니다 (종료 코드 \(status))."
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
    private var selectableSourceIDs: [String] = []

    static let installedURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Input Methods/Name7InputMethod.app", directoryHint: .isDirectory)
    static var isBundleInstalled: Bool { FileManager.default.fileExists(atPath: installedURL.path) }

    private let fileManager = FileManager.default
    private let installedURL = Installer.installedURL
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
                capsLockRomanSwitchOn: Self.isCapsLockRomanSwitchOn
            )
            currentSourceID = sources.currentSourceID
            selectableSourceIDs = sources.selectableSourceIDs
        } catch {
            message = error.localizedDescription
        }
    }

    func install() {
        refresh()
        do {
            guard let embeddedURL else { throw InstallError.embeddedBundleMissing }
            let plan = InstallPlan(
                registered: status.registered,
                enabled: status.enabled,
                bundleInstalled: status.bundleInstalled,
                bundleVersionMatches: status.bundleInstalled
                    && fileManager.contentsEqual(atPath: embeddedURL.path, andPath: installedURL.path)
            )
            if !currentSourceID.hasPrefix(InputMethodIdentity.bundleIdentifier), !currentSourceID.isEmpty {
                UserDefaults.standard.set(currentSourceID, forKey: previousSourceKey)
            }
            for step in plan.steps {
                switch step {
                case .copy:
                    try copyBundle(from: embeddedURL)
                    terminateRunningInputMethod()
                    refreshSystemInputSourceCaches()
                case .register: try run(.register, installedURL.path)
                case .enable: try run(.enable)
                }
            }
            refresh()
            if let failure = status.failure {
                message = failure
            } else {
                message = plan.steps.isEmpty
                    ? "이미 설치되어 있습니다. 아래 안내대로 입력 메뉴에서 name7을 고르세요."
                    : "설치했습니다. 아래 안내대로 입력 메뉴에서 name7을 고르세요."
            }
        } catch {
            message = error.localizedDescription
            refresh()
        }
    }

    func remove() {
        refresh()
        var restoreFailure: String?
        if currentSourceID.hasPrefix(InputMethodIdentity.bundleIdentifier),
           let fallback = InstallPlan.sourceToRestore(
               saved: UserDefaults.standard.string(forKey: previousSourceKey),
               selectable: selectableSourceIDs
           ) {
            do {
                try run(.select, fallback)
            } catch {
                restoreFailure = error.localizedDescription
            }
        }
        do {
            try run(.disable)
            terminateRunningInputMethod()
            if fileManager.fileExists(atPath: installedURL.path) {
                try fileManager.removeItem(at: installedURL)
            }
            refresh()
            message = restoreFailure.map { "제거했습니다. 다른 입력 소스로 돌리지는 못했습니다: \($0)" } ?? "제거했습니다."
        } catch {
            message = error.localizedDescription
            refresh()
        }
    }

    /// Runs the embedded input method with `--restore-caps-lock`, so the same code that maps Caps Lock
    /// removes name7's mapping from every keyboard and turns the lock off.
    func restoreCapsLock() {
        do {
            guard let executableURL = embeddedURL.flatMap({ Bundle(url: $0)?.executableURL }) else {
                throw InstallError.embeddedBundleMissing
            }
            let result = try runProcess(executableURL, [InputMethodIdentity.restoreCapsLockArgument])
            guard result.status == 0 else { throw InstallError.capsLockRestore(status: result.status) }
            message = "Caps Lock을 원래대로 돌렸습니다."
        } catch {
            message = error.localizedDescription
        }
    }

    func openInputSourceSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    @discardableResult
    private func run(_ command: InputSourceCommand, _ arguments: String...) throws -> String {
        let result = try runProcess(Bundle.main.executableURL, [InputSourceCommand.flag, command.rawValue] + arguments)
        guard result.status == 0 else {
            if result.output == InputSourceCommand.missingSourceOutput { throw InstallError.inputModeMissing }
            throw InstallError.inputSource(action: Self.actionName(command), output: result.output)
        }
        return result.output
    }

    private func runProcess(_ executableURL: URL?, _ arguments: [String]) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, output)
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

    /// macOS caches the names and icons of input modes. The menu-bar input menu (TextInputMenuAgent)
    /// keeps them until it restarts, and launchd relaunches it at once. The Keyboard settings pane reads a
    /// per-app cache built the first time it ran, so a mode a new bundle adds is missing from its add
    /// sheet until that cache is removed; macOS rebuilds it the next time the pane opens.
    private func refreshSystemInputSourceCaches() {
        for agent in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextInputMenuAgent") {
            agent.terminate()
        }
        var path = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(_CS_DARWIN_USER_CACHE_DIR, &path, path.count) > 0 else { return }
        let keyboardPane = URL(fileURLWithFileSystemRepresentation: path, isDirectory: true, relativeTo: nil)
            .appending(path: "com.apple.Keyboard-Settings.extension", directoryHint: .isDirectory)
        for name in ["com.apple.IntlDataCache.le", "com.apple.IntlDataCache.le.kbdx"] {
            try? fileManager.removeItem(at: keyboardPane.appending(path: name))
        }
    }

    private func terminateRunningInputMethod() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: InputMethodIdentity.bundleIdentifier) {
            if !app.terminate() {
                app.forceTerminate()
            }
        }
    }
}
