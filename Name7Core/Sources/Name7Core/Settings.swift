import Foundation

/// Where name7's settings live and how the app and the input method tell each other about a change.
/// The settings sit in the input method's own defaults domain; the app opens the same domain as a suite.
public enum SettingsDomain {
    public static let suiteName = InputMethodIdentity.bundleIdentifier
    /// Distributed notification posted after every write, by the app and by the input method.
    public static let changedNotification = "io.github.sleepycroc.name7.settingsChanged"
    public static let appBundleIdentifier = "io.github.sleepycroc.name7"
    /// Distributed notification the app posts so the input method shows the switch popup once with the current style.
    public static let previewPopupNotification = "io.github.sleepycroc.name7.previewPopup"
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
        languageLabel: .hanA,
        popup: .defaults
    )

    public var longPressUppercaseLock: Bool
    /// Seconds a Caps Lock press is held before it is a long press, within `thresholdRange`.
    public var longPressThreshold: TimeInterval
    public var languageLabel: LanguageLabel
    public var popup: PopupStyle

    public init(
        longPressUppercaseLock: Bool,
        longPressThreshold: TimeInterval,
        languageLabel: LanguageLabel,
        popup: PopupStyle = .defaults
    ) {
        self.longPressUppercaseLock = longPressUppercaseLock
        self.longPressThreshold = longPressThreshold
        self.languageLabel = languageLabel
        self.popup = popup
    }

    static func validThreshold(_ value: TimeInterval?) -> TimeInterval {
        clamped(value, to: thresholdRange, default: defaults.longPressThreshold)
    }
}

/// A missing or non-finite value is `fallback`; any other is clamped into `range`.
func clamped(_ value: Double?, to range: ClosedRange<Double>, default fallback: Double) -> Double {
    guard let value, value.isFinite else { return fallback }
    return min(max(value, range.lowerBound), range.upperBound)
}

/// Reads and writes `Settings` and the status values next to them in an injected `UserDefaults`.
/// It posts nothing: the app and the input method announce their writes themselves.
public struct SettingsStore {
    static let longPressKey = "longPressUppercaseLock"
    static let thresholdKey = "longPressThreshold"
    static let labelKey = "languageLabel"
    static let appPathKey = "settingsAppPath"
    static let capsLockKeyboardsSkippedKey = "capsLockKeyboardsSkipped"
    static let popupEnabledKey = "popup.enabled"
    static let popupPresetKey = "popup.preset"
    static let popupBackgroundColorKey = "popup.backgroundColor"
    static let popupTextColorKey = "popup.textColor"
    static let popupOpacityKey = "popup.opacity"
    static let popupShapeKey = "popup.shape"
    static let popupSizeKey = "popup.size"
    static let popupPositionKey = "popup.position"
    static let popupDurationKey = "popup.duration"
    static let popupKoreanTextKey = "popup.koreanText"
    static let popupEnglishTextKey = "popup.englishText"
    static let popupKeys = [
        popupEnabledKey, popupPresetKey, popupBackgroundColorKey, popupTextColorKey, popupOpacityKey, popupShapeKey,
        popupSizeKey, popupPositionKey, popupDurationKey, popupKoreanTextKey, popupEnglishTextKey,
    ]
    static let settingsKeys = [longPressKey, thresholdKey, labelKey] + popupKeys

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> Settings {
        Settings(
            longPressUppercaseLock: defaults.bool(forKey: Self.longPressKey),
            longPressThreshold: Settings.validThreshold(defaults.object(forKey: Self.thresholdKey) as? Double),
            languageLabel: value(Self.labelKey) ?? Settings.defaults.languageLabel,
            popup: loadPopup()
        )
    }

    private func loadPopup() -> PopupStyle {
        let fallback = PopupStyle.defaults
        return PopupStyle(
            enabled: defaults.object(forKey: Self.popupEnabledKey) as? Bool ?? fallback.enabled,
            preset: value(Self.popupPresetKey) ?? fallback.preset,
            backgroundColor: PopupStyle.validColor(defaults.object(forKey: Self.popupBackgroundColorKey) as? String),
            textColor: PopupStyle.validColor(defaults.object(forKey: Self.popupTextColorKey) as? String),
            opacity: clamped(defaults.object(forKey: Self.popupOpacityKey) as? Double,
                             to: PopupStyle.opacityRange, default: fallback.opacity),
            shape: value(Self.popupShapeKey) ?? fallback.shape,
            size: value(Self.popupSizeKey) ?? fallback.size,
            position: value(Self.popupPositionKey) ?? fallback.position,
            duration: clamped(defaults.object(forKey: Self.popupDurationKey) as? Double,
                              to: PopupStyle.durationRange, default: fallback.duration),
            koreanText: PopupStyle.validText(defaults.object(forKey: Self.popupKoreanTextKey) as? String),
            englishText: PopupStyle.validText(defaults.object(forKey: Self.popupEnglishTextKey) as? String)
        )
    }

    /// A stored raw value of `Value`; nil when missing or unknown.
    private func value<Value: RawRepresentable<String>>(_ key: String) -> Value? {
        (defaults.object(forKey: key) as? String).flatMap(Value.init(rawValue:))
    }

    public func save(_ settings: Settings) {
        defaults.set(settings.longPressUppercaseLock, forKey: Self.longPressKey)
        defaults.set(Settings.validThreshold(settings.longPressThreshold), forKey: Self.thresholdKey)
        defaults.set(settings.languageLabel.rawValue, forKey: Self.labelKey)
        savePopup(settings.popup)
    }

    private func savePopup(_ popup: PopupStyle) {
        defaults.set(popup.enabled, forKey: Self.popupEnabledKey)
        defaults.set(popup.preset.rawValue, forKey: Self.popupPresetKey)
        setOptional(PopupStyle.validColor(popup.backgroundColor), forKey: Self.popupBackgroundColorKey)
        setOptional(PopupStyle.validColor(popup.textColor), forKey: Self.popupTextColorKey)
        defaults.set(clamped(popup.opacity, to: PopupStyle.opacityRange, default: PopupStyle.defaults.opacity),
                     forKey: Self.popupOpacityKey)
        defaults.set(popup.shape.rawValue, forKey: Self.popupShapeKey)
        defaults.set(popup.size.rawValue, forKey: Self.popupSizeKey)
        defaults.set(popup.position.rawValue, forKey: Self.popupPositionKey)
        defaults.set(clamped(popup.duration, to: PopupStyle.durationRange, default: PopupStyle.defaults.duration),
                     forKey: Self.popupDurationKey)
        setOptional(PopupStyle.validText(popup.koreanText), forKey: Self.popupKoreanTextKey)
        setOptional(PopupStyle.validText(popup.englishText), forKey: Self.popupEnglishTextKey)
    }

    private func setOptional(_ value: String?, forKey key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    /// Removes only the settings; the last language, the app path and the Caps Lock status stay.
    public func reset() {
        for key in Self.settingsKeys {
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
