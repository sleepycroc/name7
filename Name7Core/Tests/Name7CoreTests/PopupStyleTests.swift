import Foundation
import Testing
@testable import Name7Core

@Test func theDefaultPopupIsTheOneBeforeSettings() {
    let popup = SettingsStore(defaults: MemoryDefaults()).load().popup
    #expect(popup == .defaults)
    #expect(popup.enabled)
    #expect(popup.fill == .material)
    #expect(popup.ink == .label)
    #expect(popup.opacity == 1.0)
    #expect(popup.shape == .roundedRect)
    #expect(popup.size.fontSize == 15)
    #expect(popup.position == .caret)
    #expect(popup.duration == 0.7)
    #expect(popup.text(for: .korean, uppercaseLock: false, label: .hanA) == "한")
    #expect(popup.text(for: .english, uppercaseLock: true, label: .hanA) == "A⇪")
}

@Test func aSavedPopupLoadsBack() {
    let defaults = MemoryDefaults()
    var settings = Settings.defaults
    settings.popup = PopupStyle(
        enabled: false, preset: .accent, backgroundColor: "#102030", textColor: "#FFEEDD", opacity: 0.55,
        shape: .circle, size: .large, position: .screenCenter, duration: 1.4, koreanText: "가", englishText: "en"
    )
    SettingsStore(defaults: defaults).save(settings)
    #expect(SettingsStore(defaults: defaults).load() == settings)
}

@Test(arguments: [(0.1, 0.3), (0.3, 0.3), (0.65, 0.65), (1.0, 1.0), (1.5, 1.0), (Double.nan, 1.0)])
func theOpacityIsClampedAndANonFiniteOneIsTheDefault(stored: Double, loaded: Double) {
    let defaults = MemoryDefaults()
    defaults.set(stored, forKey: SettingsStore.popupOpacityKey)
    #expect(SettingsStore(defaults: defaults).load().popup.opacity == loaded)
}

@Test(arguments: [(0.1, 0.3), (1.2, 1.2), (2.0, 2.0), (5.0, 2.0), (-Double.infinity, 0.7)])
func theDurationIsClampedAndANonFiniteOneIsTheDefault(stored: Double, loaded: Double) {
    let defaults = MemoryDefaults()
    defaults.set(stored, forKey: SettingsStore.popupDurationKey)
    #expect(SettingsStore(defaults: defaults).load().popup.duration == loaded)
}

@Test func savingClampsTheOpacityAndTheDuration() {
    let defaults = MemoryDefaults()
    var settings = Settings.defaults
    settings.popup.opacity = 0
    settings.popup.duration = 9
    SettingsStore(defaults: defaults).save(settings)
    #expect(defaults.object(forKey: SettingsStore.popupOpacityKey) as? Double == 0.3)
    #expect(defaults.object(forKey: SettingsStore.popupDurationKey) as? Double == 2.0)
}

@Test(arguments: [
    ("#a1b2c3", "#A1B2C3"), ("#FFFFFF", "#FFFFFF"), ("red", nil), ("#12345", nil), ("#1234567", nil),
    ("#GG0000", nil), ("123456", nil), ("#+12345", nil), ("", nil),
] as [(String, String?)])
func colorsAreHexOrNil(stored: String, loaded: String?) {
    let defaults = MemoryDefaults()
    defaults.set(stored, forKey: SettingsStore.popupBackgroundColorKey)
    defaults.set(stored, forKey: SettingsStore.popupTextColorKey)
    let popup = SettingsStore(defaults: defaults).load().popup
    #expect(popup.backgroundColor == loaded)
    #expect(popup.textColor == loaded)
}

@Test func savingAnInvalidColorOrEmptyTextRemovesTheKey() {
    let defaults = MemoryDefaults()
    defaults.set("#000000", forKey: SettingsStore.popupBackgroundColorKey)
    defaults.set("가", forKey: SettingsStore.popupKoreanTextKey)
    var settings = Settings.defaults
    settings.popup.backgroundColor = "blue"
    settings.popup.koreanText = "  "
    SettingsStore(defaults: defaults).save(settings)
    #expect(defaults.object(forKey: SettingsStore.popupBackgroundColorKey) == nil)
    #expect(defaults.object(forKey: SettingsStore.popupKoreanTextKey) == nil)
}

@Test(arguments: [
    ("  가나  ", "가나"), ("abcdef", "abcd"), ("한국어로", "한국어로"), ("   ", nil), ("", nil), ("\n가\n", "가"),
] as [(String, String?)])
func textsAreTrimmedAndCutToFourCharacters(stored: String, loaded: String?) {
    let defaults = MemoryDefaults()
    defaults.set(stored, forKey: SettingsStore.popupKoreanTextKey)
    defaults.set(stored, forKey: SettingsStore.popupEnglishTextKey)
    let popup = SettingsStore(defaults: defaults).load().popup
    #expect(popup.koreanText == loaded)
    #expect(popup.englishText == loaded)
}

@Test func unknownPopupValuesLoadAsTheDefaults() {
    let defaults = MemoryDefaults()
    for key in [SettingsStore.popupPresetKey, SettingsStore.popupShapeKey, SettingsStore.popupSizeKey,
                SettingsStore.popupPositionKey] {
        defaults.set("sparkly", forKey: key)
    }
    defaults.set("yes", forKey: SettingsStore.popupEnabledKey)
    #expect(SettingsStore(defaults: defaults).load().popup == .defaults)
}

@Test func resetRemovesEveryPopupKey() {
    let defaults = MemoryDefaults()
    let store = SettingsStore(defaults: defaults)
    var settings = Settings.defaults
    settings.popup = PopupStyle(
        enabled: false, preset: .dark, backgroundColor: "#111111", textColor: "#222222", opacity: 0.4,
        shape: .pill, size: .small, position: .mouse, duration: 1.0, koreanText: "K", englishText: "E"
    )
    store.save(settings)

    store.reset()

    #expect(store.load().popup == .defaults)
    for key in SettingsStore.popupKeys {
        #expect(defaults.object(forKey: key) == nil)
    }
}

@Test func customTextsReplaceTheLabelPerLanguage() {
    var popup = PopupStyle.defaults
    popup.koreanText = "가"
    #expect(popup.text(for: .korean, uppercaseLock: false, label: .koEn) == "가")
    #expect(popup.text(for: .english, uppercaseLock: false, label: .koEn) == "EN")
    popup.englishText = "abc"
    #expect(popup.text(for: .english, uppercaseLock: false, label: .koEn) == "abc")
    #expect(popup.text(for: .english, uppercaseLock: true, label: .koEn) == "abc⇪")
}

@Test func presetsPickTheirFillAndInk() {
    let expected: [PopupStyle.Preset: (PopupFill, PopupInk)] = [
        .standard: (.material, .label),
        .light: (.color(.white), .color(.black)),
        .dark: (.color(PopupColor(red: 0x26, green: 0x26, blue: 0x26)), .color(.white)),
        .accent: (.systemAccent, .color(.white)),
    ]
    for preset in PopupStyle.Preset.allCases {
        var popup = PopupStyle.defaults
        popup.preset = preset
        #expect(popup.fill == expected[preset]?.0)
        #expect(popup.ink == expected[preset]?.1)
    }
}

@Test func customColorsOverrideThePresetWithSolidColors() {
    var popup = PopupStyle.defaults
    popup.backgroundColor = "#FF8000"
    popup.textColor = "#000080"
    #expect(popup.fill == .color(PopupColor(red: 255, green: 128, blue: 0)))
    #expect(popup.ink == .color(PopupColor(red: 0, green: 0, blue: 128)))
}

@Test func popupColorsRoundTripThroughHexAndComponents() {
    let color = PopupColor(sRGBRed: 1, green: 0.5, blue: -0.2)
    #expect(color == PopupColor(red: 255, green: 128, blue: 0))
    #expect(color.hex == "#FF8000")
    #expect(PopupColor(hex: color.hex) == color)
    #expect(color.redComponent == 1)
    #expect(color.blueComponent == 0)
}
