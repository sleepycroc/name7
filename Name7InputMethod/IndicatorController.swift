import AppKit
import Carbon
import Name7Core

/// Shows the current language as `한` / `A` / `A⇪` in name7's menu bar item and, on every switch, briefly
/// next to the caret. The item carries name7's menu: the languages to pick from, then the options other
/// features add. Caps Lock never switches the macOS input source, so the item, not the input menu, is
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
    private var stateObservation: ObservationToken?
    private var sourceObservation: NSObjectProtocol?

    static func start(runtime: InputRuntime) {
        current = IndicatorController(runtime: runtime)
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
        sourceObservation = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.showWhileSelected() }
        }
        showWhileSelected()
    }

    /// The item belongs to name7, so it hides while another input source is selected.
    private func showWhileSelected() {
        let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let bundleID = source.flatMap { TISGetInputSourceProperty($0, kTISPropertyBundleID) }
            .map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String }
        statusItem.isVisible = bundleID == InputMethodIdentity.bundleIdentifier
    }

    @objc private func pickLanguage(_ sender: NSMenuItem) {
        guard let mode = (sender.representedObject as? String).flatMap(InputMode.init(rawValue:)) else { return }
        runtime.send(.selectMode(mode))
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

    private func show(_ change: StateChange) {
        let title = change.mode == .korean ? "한" : (change.uppercaseLock ? "A⇪" : "A")
        statusItem.button?.title = title
        for (mode, item) in languageItems {
            item.state = mode == change.mode ? .on : .off
        }
        guard change.reason != .restored else { return }
        let caret = runtime.caretRect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        // A long press always ends in English and its point is the uppercase lock, so say so in words.
        let text = change.reason == .capsLockLongPress
            ? (change.uppercaseLock ? "대문자 고정 켬" : "대문자 고정 끔")
            : title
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
