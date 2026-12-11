import AppKit
import Name7Core

/// Shows the current language as `한` / `A` / `A⇪` (or the label style picked in settings) in name7's menu
/// bar item and, on every switch, briefly next to the caret. The item carries name7's menu: the languages
/// to pick from, the options other features add, then "설정…". Caps Lock never switches the macOS input source, so the item, not the input menu, is
/// where the language shows; it is visible only while name7 is the selected input source.
@MainActor
final class IndicatorController: NSObject {
    private static var current: IndicatorController?

    private let runtime: InputRuntime
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popup = ModePopup()
    private var languageItems: [InputMode: NSMenuItem] = [:]
    /// A tap that happened while the Caps Lock key is still down; shown at the release unless a long
    /// press replaces it first.
    private var heldTap: StateChange?
    /// The change the item shows, so a new label style can re-title it.
    private var shownChange: StateChange?
    private var stateObservation: ObservationToken?

    static func start(runtime: InputRuntime) {
        current = IndicatorController(runtime: runtime)
    }

    /// Ends name7's menu with "설정…"; called once every feature has added its options.
    static func addSettingsItem() {
        guard let current else { return }
        let item = NSMenuItem(title: "설정…", action: #selector(openSettings(_:)), keyEquivalent: "")
        item.target = current
        current.runtime.menu.addItem(.separator())
        current.runtime.menu.addItem(item)
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
        super.init()
        for mode in InputMode.allCases {
            let item = NSMenuItem(title: mode.menuTitle, action: #selector(pickLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            runtime.menu.addItem(item)
            languageItems[mode] = item
        }
        runtime.menu.addItem(.separator())
        statusItem.menu = runtime.menu
        stateObservation = runtime.state.addObserver { [weak self] change in
            self?.stateChanged(change)
        }
        runtime.capsLockReleased = { [weak self] in
            self?.showHeldTap()
        }
        runtime.selectionChanged = { [weak self] in
            self?.showWhileSelected()
        }
        runtime.observeSettings { [weak self] _ in
            guard let self, let shownChange else { return }
            statusItem.button?.title = title(of: shownChange)
        }
        showWhileSelected()
    }

    /// The item belongs to name7, so it hides while another input source is selected.
    private func showWhileSelected() {
        statusItem.isVisible = runtime.isSelected
    }

    @objc private func pickLanguage(_ sender: NSMenuItem) {
        guard let mode = (sender.representedObject as? String).flatMap(InputMode.init(rawValue:)) else { return }
        runtime.send(.selectMode(mode))
    }

    /// Opens the build that recorded its path first, so the matching app opens when several Debug builds
    /// exist, then whatever app has name7's bundle id.
    @objc private func openSettings(_ sender: NSMenuItem) {
        CFPreferencesAppSynchronize(SettingsDomain.suiteName as CFString)
        let recorded = runtime.settingsStore.appPath.flatMap { path in
            FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path, isDirectory: true) : nil
        }
        guard let url = recorded
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: SettingsDomain.appBundleIdentifier)
        else {
            Log.settings.error("name7 app not found")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error {
                Log.settings.error("opening the name7 app failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func stateChanged(_ change: StateChange) {
        if change.reason == .capsLockTap, runtime.capsLockHeld {
            heldTap = change
            return
        }
        heldTap = nil
        show(change)
    }

    private func showHeldTap() {
        guard let tap = heldTap else { return }
        heldTap = nil
        show(tap)
    }

    private func title(of change: StateChange) -> String {
        runtime.settings.languageLabel.title(for: change.mode, uppercaseLock: change.uppercaseLock)
    }

    private func show(_ change: StateChange) {
        let itemTitle = title(of: change)
        shownChange = change
        statusItem.button?.title = itemTitle
        for (mode, item) in languageItems {
            item.state = mode == change.mode ? .on : .off
        }
        guard change.reason != .restored else { return }
        let caret = runtime.caretRect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        // A long press always ends in English and its point is the uppercase lock, so say so in words.
        let text = change.reason == .capsLockLongPress
            ? (change.uppercaseLock ? "대문자 고정 켬" : "대문자 고정 끔")
            : itemTitle
        popup.show(text, near: caret)
    }
}

private extension InputMode {
    var menuTitle: String {
        switch self {
        case .korean: "한국어"
        case .english: "영어"
        }
    }
}

/// One reused borderless panel that never takes key or main status, so the app being typed in keeps focus.
@MainActor
private final class ModePopup {
    private static let visibleDuration: Duration = .milliseconds(700)
    private static let fadeDuration: TimeInterval = 0.2

    private let panel = NonActivatingPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
    )
    private let label = NSTextField(labelWithString: "")
    private var hideTask: Task<Void, Never>?

    init() {
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]

        let background = NSVisualEffectView()
        background.material = .hudWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 6
        background.layer?.masksToBounds = true

        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: background.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: background.centerYAnchor),
        ])
        panel.contentView = background
    }

    func show(_ text: String, near caret: NSRect) {
        hideTask?.cancel()
        label.stringValue = text
        let labelSize = label.fittingSize
        let size = NSSize(width: max(labelSize.width + 16, 30), height: labelSize.height + 10)
        let visibleFrame = Self.screen(containing: caret.origin)?.visibleFrame ?? .zero
        panel.setFrame(PopupPlacement.frame(size: size, caret: caret, visibleFrame: visibleFrame), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideTask = Task { [panel] in
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.fadeDuration
                panel.animator().alphaValue = 0
            }
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private static func screen(containing point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }
}

private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
