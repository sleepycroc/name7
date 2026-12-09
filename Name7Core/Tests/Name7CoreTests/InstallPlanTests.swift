import Testing
import Name7Core

struct InstallPlanTests {
    struct SourceCase: Sendable, CustomTestStringConvertible {
        let registered: Bool
        let enabled: Bool
        let selected: Bool
        let expected: [InstallPlan.Step]
        var testDescription: String { "registered=\(registered) enabled=\(enabled) selected=\(selected)" }
    }

    struct BundleCase: Sendable, CustomTestStringConvertible {
        let installed: Bool
        let versionMatches: Bool
        let expected: [InstallPlan.Step]
        var testDescription: String { "installed=\(installed) versionMatches=\(versionMatches)" }
    }

    static let sourceCases: [SourceCase] = [
        SourceCase(registered: false, enabled: false, selected: false, expected: [.register, .enable, .select]),
        SourceCase(registered: false, enabled: false, selected: true, expected: [.register, .enable, .select]),
        SourceCase(registered: false, enabled: true, selected: false, expected: [.register, .enable, .select]),
        SourceCase(registered: false, enabled: true, selected: true, expected: [.register, .enable, .select]),
        SourceCase(registered: true, enabled: false, selected: false, expected: [.enable, .select]),
        SourceCase(registered: true, enabled: false, selected: true, expected: [.enable, .select]),
        SourceCase(registered: true, enabled: true, selected: false, expected: [.select]),
        SourceCase(registered: true, enabled: true, selected: true, expected: []),
    ]

    static let bundleCases: [BundleCase] = [
        BundleCase(installed: false, versionMatches: false, expected: [.copy]),
        BundleCase(installed: false, versionMatches: true, expected: [.copy]),
        BundleCase(installed: true, versionMatches: false, expected: [.copy]),
        BundleCase(installed: true, versionMatches: true, expected: []),
    ]

    @Test(arguments: sourceCases, bundleCases)
    func stepsRunOnlyWhenNeededInOrder(source: SourceCase, bundle: BundleCase) {
        let plan = InstallPlan(
            registered: source.registered,
            enabled: source.enabled,
            selected: source.selected,
            bundleInstalled: bundle.installed,
            bundleVersionMatches: bundle.versionMatches
        )
        #expect(plan.steps == bundle.expected + source.expected)
    }
}
