import Foundation

/// Where name7's settings live and how the app and the input method tell each other about a change.
/// The settings sit in the input method's own defaults domain; the app opens the same domain as a suite.
public enum SettingsDomain {
    public static let suiteName = InputMethodIdentity.bundleIdentifier
    /// Distributed notification posted after every write, by the app and by the input method.
    public static let changedNotification = "io.github.sleepycroc.name7.settingsChanged"
    public static let appBundleIdentifier = "io.github.sleepycroc.name7"
}

/// How name7's menu bar item names the languages.
public enum LanguageLabel: String, CaseIterable, Sendable {
    case hanA
    case gaA
    case koEn

    /// The English title gains `⇪` while the uppercase lock is on.
    public func title(for mode: InputMode, uppercaseLock: Bool) -> String {
        switch mode {
        case .korean:
            return self == .koEn ? "KO" : (self == .gaA ? "가" : "한")
        case .english:
            let english = self == .koEn ? "EN" : "A"
            return uppercaseLock ? english + "⇪" : english
        }
    }
}

/// The user's settings. Every default reproduces name7's behavior before settings existed.
public struct Settings: Equatable, Sendable {
    public static let thresholdRange: ClosedRange<TimeInterval> = 0.3...1.0
    public static let defaults = Settings(
        longPressUppercaseLock: false,
        longPressThreshold: CapsPressClassifier.defaultThreshold,
        languageLabel: .hanA
    )

    public var longPressUppercaseLock: Bool
    /// Seconds a Caps Lock press is held before it is a long press, within `thresholdRange`.
    public var longPressThreshold: TimeInterval
    public var languageLabel: LanguageLabel

    public init(longPressUppercaseLock: Bool, longPressThreshold: TimeInterval, languageLabel: LanguageLabel) {
        self.longPressUppercaseLock = longPressUppercaseLock
        self.longPressThreshold = longPressThreshold
        self.languageLabel = languageLabel
    }

    /// A missing or non-finite value is the default; any other is clamped into `thresholdRange`.
    static func validThreshold(_ value: TimeInterval?) -> TimeInterval {
        guard let value, value.isFinite else { return defaults.longPressThreshold }
        return min(max(value, thresholdRange.lowerBound), thresholdRange.upperBound)
    }
}

/// Reads and writes `Settings` and the status values next to them in an injected `UserDefaults`.
/// It posts nothing: the app and the input method announce their writes themselves.
public struct SettingsStore {
    static let longPressKey = "longPressUppercaseLock"
    static let thresholdKey = "longPressThreshold"
    static let labelKey = "languageLabel"
    static let appPathKey = "settingsAppPath"
    static let capsLockKeyboardsSkippedKey = "capsLockKeyboardsSkipped"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> Settings {
        Settings(
            longPressUppercaseLock: defaults.bool(forKey: Self.longPressKey),
            longPressThreshold: Settings.validThreshold(defaults.object(forKey: Self.thresholdKey) as? Double),
            languageLabel: (defaults.object(forKey: Self.labelKey) as? String).flatMap(LanguageLabel.init(rawValue:))
                ?? Settings.defaults.languageLabel
        )
    }

    public func save(_ settings: Settings) {
        defaults.set(settings.longPressUppercaseLock, forKey: Self.longPressKey)
        defaults.set(Settings.validThreshold(settings.longPressThreshold), forKey: Self.thresholdKey)
        defaults.set(settings.languageLabel.rawValue, forKey: Self.labelKey)
    }

    /// Removes only the settings; the last language, the app path and the Caps Lock status stay.
    public func reset() {
        for key in [Self.longPressKey, Self.thresholdKey, Self.labelKey] {
            defaults.removeObject(forKey: key)
        }
    }

    /// The app's own path, recorded by the app at launch so "설정…" opens that build first.
    public var appPath: String? {
        get { defaults.object(forKey: Self.appPathKey) as? String }
        nonmutating set { defaults.set(newValue, forKey: Self.appPathKey) }
    }

    /// How many keyboards the input method could not map Caps Lock on, because the user already maps
    /// that key or the keyboard's mapping list could not be read.
    public var capsLockKeyboardsSkipped: Int {
        get { defaults.object(forKey: Self.capsLockKeyboardsSkippedKey) as? Int ?? 0 }
        nonmutating set { defaults.set(newValue, forKey: Self.capsLockKeyboardsSkippedKey) }
    }
}
