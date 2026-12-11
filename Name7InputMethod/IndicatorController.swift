import AppKit
import Name7Core

/// Shows the current language as `한` / `A` / `A⇪` (or the label style picked in settings) in name7's menu
/// bar item and, on every switch, briefly in a popup drawn as the settings say. The item carries name7's menu: the languages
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
    private var previewObservation: NSObjectProtocol?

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
        previewObservation = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(SettingsDomain.previewPopupNotification), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { IndicatorController.current?.showPreview() }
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
        let style = runtime.settings.popup
        guard change.reason != .restored, style.enabled else { return }
        // A long press always ends in English and its point is the uppercase lock, so say so in words.
        let text = change.reason == .capsLockLongPress
            ? (change.uppercaseLock ? "대문자 고정 켬" : "대문자 고정 끔")
            : style.text(for: change.mode, uppercaseLock: change.uppercaseLock, label: runtime.settings.languageLabel)
        popup.show(text, style: style, caret: runtime.caretRect())
    }

    /// "실제로 띄워 보기" in the app: the Korean text once with the current style. The app has the focus, so
    /// there is no caret to follow and a caret position falls back to the mouse.
    private func showPreview() {
        let settings = runtime.settings
        Log.settings.notice("popup preview")
        popup.show(
            settings.popup.text(for: .korean, uppercaseLock: false, label: settings.languageLabel),
            style: settings.popup,
            caret: nil
        )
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
/// Its look comes from `PopupStyle`: the HUD material or a solid color under a sibling label, so the
/// opacity fades the background only.
@MainActor
private final class ModePopup {
    private static let fadeDuration: TimeInterval = 0.2

    private let panel = NonActivatingPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
    )
    private let content = NSView()
    private let material = NSVisualEffectView()
    private let solid = NSView()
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

        content.wantsLayer = true
        content.layer?.masksToBounds = true
        material.material = .hudWindow
        material.state = .active
        solid.wantsLayer = true
        for background in [material, solid] {
            background.frame = content.bounds
            background.autoresizingMask = [.width, .height]
            content.addSubview(background)
        }

        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: content.centerYAnchor),
        ])
        panel.contentView = content
    }

    /// Shows `text` for the style's duration. Next to the caret falls back to the mouse when `caret` is nil;
    /// the screen center is the center of the screen with the caret (or the mouse).
    func show(_ text: String, style: PopupStyle, caret: NSRect?) {
        hideTask?.cancel()
        apply(style)
        label.stringValue = text
        let layout = PopupLayout(fitting: label.fittingSize, shape: style.shape)
        let mouse = NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let anchor = style.position == .mouse ? mouse : (caret ?? mouse)
        let visibleFrame = Self.screen(containing: anchor.origin)?.visibleFrame ?? .zero
        let frame = style.position == .screenCenter
            ? PopupPlacement.centered(size: layout.size, in: visibleFrame)
            : PopupPlacement.frame(size: layout.size, caret: anchor, visibleFrame: visibleFrame)
        content.layer?.cornerRadius = layout.cornerRadius
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideTask = Task { [panel] in
            try? await Task.sleep(for: .seconds(style.duration))
            guard !Task.isCancelled else { return }
            await NSAnimationContext.runAnimationGroup { context in
                context.duration = Self.fadeDuration
                panel.animator().alphaValue = 0
            }
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private func apply(_ style: PopupStyle) {
        label.font = .systemFont(ofSize: style.size.fontSize, weight: .semibold)
        label.textColor = style.ink.nsColor
        switch style.fill {
        case .material:
            material.isHidden = false
            solid.isHidden = true
        case .systemAccent:
            showSolid(.controlAccentColor)
        case .color(let color):
            showSolid(color.nsColor)
        }
        material.alphaValue = style.opacity
        solid.alphaValue = style.opacity
    }

    private func showSolid(_ color: NSColor) {
        material.isHidden = true
        solid.isHidden = false
        solid.layer?.backgroundColor = color.cgColor
    }

    private static func screen(containing point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    }
}

private extension PopupInk {
    var nsColor: NSColor {
        switch self {
        case .label: .labelColor
        case .color(let color): color.nsColor
        }
    }
}

private extension PopupColor {
    var nsColor: NSColor {
        NSColor(srgbRed: redComponent, green: greenComponent, blue: blueComponent, alpha: 1)
    }
}

private final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
