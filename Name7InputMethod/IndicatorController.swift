import AppKit
import Name7Core

/// Shows the current mode briefly next to the caret on every switch. The input menu's mode icon shows
/// the language in the menu bar, so name7's own status item appears only while the uppercase lock is on.
@MainActor
final class IndicatorController {
    private static var current: IndicatorController?

    private let runtime: InputRuntime
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popup = ModePopup()
    private var stateObservation: ObservationToken?

    static func start(runtime: InputRuntime) {
        current = IndicatorController(runtime: runtime)
    }

    private init(runtime: InputRuntime) {
        self.runtime = runtime
        stateObservation = runtime.state.addObserver { [weak self] change in
            self?.show(change)
        }
    }

    private func show(_ change: StateChange) {
        let title = change.mode == .korean ? "한" : (change.uppercaseLock ? "A⇪" : "A")
        statusItem.button?.title = title
        statusItem.isVisible = change.uppercaseLock
        guard change.reason != .restored else { return }
        let caret = runtime.caretRect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        // A long press always ends in English and its point is the uppercase lock, so say so in words.
        let text = change.reason == .capsLockLongPress
            ? (change.uppercaseLock ? "대문자 고정 켬" : "대문자 고정 끔")
            : title
        popup.show(text, near: caret)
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
