import Foundation
import Testing
@testable import Name7Core

@Test func anEmptyStoreLoadsTheDefaults() {
    let store = SettingsStore(defaults: MemoryDefaults())
    #expect(store.load() == .defaults)
    #expect(Settings.defaults.longPressUppercaseLock == false)
    #expect(Settings.defaults.longPressThreshold == 0.5)
    #expect(Settings.defaults.languageLabel == .hanA)
    #expect(store.appPath == nil)
    #expect(store.capsLockKeyboardsSkipped == 0)
}

@Test func savedSettingsLoadBack() {
    let defaults = MemoryDefaults()
    let settings = Settings(longPressUppercaseLock: true, longPressThreshold: 0.75, languageLabel: .koEn)
    SettingsStore(defaults: defaults).save(settings)
    #expect(SettingsStore(defaults: defaults).load() == settings)
}

@Test(arguments: [(0.1, 0.3), (0.3, 0.3), (1.0, 1.0), (2.5, 1.0), (Double.nan, 0.5), (Double.infinity, 0.5)])
func theThresholdIsClampedAndANonFiniteOneIsTheDefault(stored: Double, loaded: Double) {
    let defaults = MemoryDefaults()
    defaults.set(stored, forKey: SettingsStore.thresholdKey)
    #expect(SettingsStore(defaults: defaults).load().longPressThreshold == loaded)
}

@Test func savingClampsTheThreshold() {
    let defaults = MemoryDefaults()
    var settings = Settings.defaults
    settings.longPressThreshold = 0.1
    SettingsStore(defaults: defaults).save(settings)
    #expect(defaults.object(forKey: SettingsStore.thresholdKey) as? Double == 0.3)
}

@Test func anUnknownLabelLoadsAsTheDefault() {
    let defaults = MemoryDefaults()
    defaults.set("emoji", forKey: SettingsStore.labelKey)
    #expect(SettingsStore(defaults: defaults).load().languageLabel == .hanA)
}

@Test func resetRemovesTheSettingsAndKeepsTheRest() {
    let defaults = MemoryDefaults()
    let store = SettingsStore(defaults: defaults)
    store.save(Settings(longPressUppercaseLock: true, longPressThreshold: 0.9, languageLabel: .gaA))
    defaults.set("english", forKey: SharedInputState.modeKey)
    store.appPath = "/Applications/name7.app"
    store.capsLockKeyboardsSkipped = 2

    store.reset()

    #expect(store.load() == .defaults)
    for key in [SettingsStore.longPressKey, SettingsStore.thresholdKey, SettingsStore.labelKey] {
        #expect(defaults.object(forKey: key) == nil)
    }
    #expect(defaults.string(forKey: SharedInputState.modeKey) == "english")
    #expect(store.appPath == "/Applications/name7.app")
    #expect(store.capsLockKeyboardsSkipped == 2)
}

@Test func everyLabelTitlesEveryModeAndLock() {
    let expected: [LanguageLabel: [String]] = [
        .hanA: ["한", "한", "A", "A⇪"],
        .gaA: ["가", "가", "A", "A⇪"],
        .koEn: ["KO", "KO", "EN", "EN⇪"],
    ]
    for label in LanguageLabel.allCases {
        let titles = [InputMode.korean, .english].flatMap { mode in
            [false, true].map { label.title(for: mode, uppercaseLock: $0) }
        }
        #expect(titles == expected[label])
    }
}
