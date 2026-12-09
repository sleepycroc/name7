/// Decides which installation steps still have to run, so that pressing
/// "설치" any number of times never registers or enables the input source twice
/// (repeated `TISRegisterInputSource` / `TISEnableInputSource` calls pile up
/// duplicate entries in the input-source list on macOS 26).
///
/// `enabled` means the input menu lists the source. On macOS 26 that needs the
/// user to add it in System Settings, so a source that TIS reports as enabled
/// but that the user never added still counts as not enabled.
public struct InstallPlan: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        case copy
        case register
        case enable
        case select
    }

    public var registered: Bool
    public var enabled: Bool
    public var selected: Bool
    public var bundleInstalled: Bool
    public var bundleVersionMatches: Bool

    public init(registered: Bool, enabled: Bool, selected: Bool, bundleInstalled: Bool, bundleVersionMatches: Bool) {
        self.registered = registered
        self.enabled = enabled
        self.selected = selected
        self.bundleInstalled = bundleInstalled
        self.bundleVersionMatches = bundleVersionMatches
    }

    /// The steps to run, in order. A source that still has to be registered
    /// cannot already be enabled, and one that has to be enabled cannot
    /// already be selected, so each later step follows from the earlier ones.
    public var steps: [Step] {
        let needsRegister = !registered
        let needsEnable = needsRegister || !enabled
        let needsSelect = needsEnable || !selected
        var steps: [Step] = []
        if !bundleInstalled || !bundleVersionMatches { steps.append(.copy) }
        if needsRegister { steps.append(.register) }
        if needsEnable { steps.append(.enable) }
        if needsSelect { steps.append(.select) }
        return steps
    }
}
