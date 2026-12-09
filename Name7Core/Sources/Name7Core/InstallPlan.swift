/// Decides which installation steps still have to run, so that pressing
/// "설치" any number of times never registers or enables the input source twice
/// (repeated `TISRegisterInputSource` / `TISEnableInputSource` calls pile up
/// duplicate entries in the input-source list on macOS 26).
///
/// The plan stops at enabling. On macOS 26 a user-level input method appears in
/// the input menu only after the user adds it in System Settings, and no
/// permission-free signal tells whether that happened, so selecting it is left
/// to the user.
public struct InstallPlan: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case copy
        case register
        case enable
    }

    public var registered: Bool
    public var enabled: Bool
    public var bundleInstalled: Bool
    public var bundleVersionMatches: Bool

    public init(registered: Bool, enabled: Bool, bundleInstalled: Bool, bundleVersionMatches: Bool) {
        self.registered = registered
        self.enabled = enabled
        self.bundleInstalled = bundleInstalled
        self.bundleVersionMatches = bundleVersionMatches
    }

    /// The steps to run, in order. A source that still has to be registered
    /// cannot already be enabled, so enabling follows from registering.
    public var steps: [Step] {
        let needsRegister = !registered
        var steps: [Step] = []
        if !bundleInstalled || !bundleVersionMatches { steps.append(.copy) }
        if needsRegister { steps.append(.register) }
        if needsRegister || !enabled { steps.append(.enable) }
        return steps
    }

    /// The first step that a fresh read after installing does not confirm, or
    /// nil when the bundle is installed and the source registered and enabled.
    public static func unconfirmedStep(bundleInstalled: Bool, registered: Bool, enabled: Bool) -> Step? {
        if !bundleInstalled { return .copy }
        if !registered { return .register }
        if !enabled { return .enable }
        return nil
    }

    /// The source to select before removing name7 while it is current: the one
    /// saved at install time if it is still selectable, otherwise 두벌식, ABC or
    /// any selectable source; nil when nothing else can be selected.
    public static func sourceToRestore(saved: String?, selectable: [String]) -> String? {
        let preferred = [saved].compactMap { $0 } + ["com.apple.inputmethod.Korean.2SetKorean", "com.apple.keylayout.ABC"]
        return preferred.first(where: selectable.contains) ?? selectable.first
    }
}
