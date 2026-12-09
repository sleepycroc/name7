import Testing
import Name7Core

struct InstallPlanTests {
    struct SourceCase: Sendable, CustomTestStringConvertible {
        let registered: Bool
        let enabled: Bool
        let expected: [InstallPlan.Step]
        var testDescription: String { "registered=\(registered) enabled=\(enabled)" }
    }

    struct BundleCase: Sendable, CustomTestStringConvertible {
        let installed: Bool
        let versionMatches: Bool
        let expected: [InstallPlan.Step]
        var testDescription: String { "installed=\(installed) versionMatches=\(versionMatches)" }
    }

    struct CheckCase: Sendable, CustomTestStringConvertible {
        let bundleInstalled: Bool
        let registered: Bool
        let enabled: Bool
        let expected: InstallPlan.Step?
        var testDescription: String { "installed=\(bundleInstalled) registered=\(registered) enabled=\(enabled)" }
    }

    static let sourceCases: [SourceCase] = [
        SourceCase(registered: false, enabled: false, expected: [.register, .enable]),
        SourceCase(registered: false, enabled: true, expected: [.register, .enable]),
        SourceCase(registered: true, enabled: false, expected: [.enable]),
        SourceCase(registered: true, enabled: true, expected: []),
    ]

    static let bundleCases: [BundleCase] = [
        BundleCase(installed: false, versionMatches: false, expected: [.copy]),
        BundleCase(installed: false, versionMatches: true, expected: [.copy]),
        BundleCase(installed: true, versionMatches: false, expected: [.copy]),
        BundleCase(installed: true, versionMatches: true, expected: []),
    ]

    static let checkCases: [CheckCase] = [
        CheckCase(bundleInstalled: false, registered: false, enabled: false, expected: .copy),
        CheckCase(bundleInstalled: false, registered: true, enabled: true, expected: .copy),
        CheckCase(bundleInstalled: true, registered: false, enabled: false, expected: .register),
        CheckCase(bundleInstalled: true, registered: false, enabled: true, expected: .register),
        CheckCase(bundleInstalled: true, registered: true, enabled: false, expected: .enable),
        CheckCase(bundleInstalled: true, registered: true, enabled: true, expected: nil),
    ]

    @Test(arguments: sourceCases, bundleCases)
    func stepsRunOnlyWhenNeededInOrder(source: SourceCase, bundle: BundleCase) {
        let plan = InstallPlan(
            registered: source.registered,
            enabled: source.enabled,
            bundleInstalled: bundle.installed,
            bundleVersionMatches: bundle.versionMatches
        )
        #expect(plan.steps == bundle.expected + source.expected)
    }

    @Test(arguments: checkCases)
    func firstUnconfirmedStepIsReported(check: CheckCase) {
        let step = InstallPlan.unconfirmedStep(
            bundleInstalled: check.bundleInstalled,
            registered: check.registered,
            enabled: check.enabled
        )
        #expect(step == check.expected)
    }

    struct RestoreCase: Sendable, CustomTestStringConvertible {
        let saved: String?
        let selectable: [String]
        let expected: String?
        var testDescription: String { "saved=\(saved ?? "nil") selectable=\(selectable)" }
    }

    static let dubeolsik = "com.apple.inputmethod.Korean.2SetKorean"
    static let abc = "com.apple.keylayout.ABC"
    static let pinyin = "com.apple.inputmethod.SCIM.ITABC"
    static let dvorak = "com.apple.keylayout.Dvorak"

    static let restoreCases: [RestoreCase] = [
        RestoreCase(saved: pinyin, selectable: [abc, dubeolsik, pinyin], expected: pinyin),
        RestoreCase(saved: pinyin, selectable: [abc, dubeolsik], expected: dubeolsik),
        RestoreCase(saved: nil, selectable: [abc, dubeolsik], expected: dubeolsik),
        RestoreCase(saved: pinyin, selectable: [dvorak, abc], expected: abc),
        RestoreCase(saved: pinyin, selectable: [dvorak], expected: dvorak),
        RestoreCase(saved: pinyin, selectable: [], expected: nil),
    ]

    @Test(arguments: restoreCases)
    func removalFallsBackWhenTheSavedSourceIsGone(restore: RestoreCase) {
        #expect(InstallPlan.sourceToRestore(saved: restore.saved, selectable: restore.selectable) == restore.expected)
    }
}
