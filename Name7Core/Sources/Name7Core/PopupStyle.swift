import Foundation

/// How the switch popup looks, where it shows and for how long. The defaults are the popup before
/// settings existed: system HUD material, corner radius 6, 15 pt, next to the caret, 0.7 s.
public struct PopupStyle: Equatable, Sendable {
    public enum Preset: String, CaseIterable, Sendable {
        /// The system HUD material, following dark and light mode.
        case standard
        case light
        case dark
        /// The system accent color with white text.
        case accent
    }

    public enum Shape: String, CaseIterable, Sendable {
        case roundedRect
        case pill
        /// A circle while the text fits in one, else a pill of the same height.
        case circle
    }

    public enum Size: String, CaseIterable, Sendable {
        case small
        case medium
        case large

        public var fontSize: Double {
            switch self {
            case .small: 12
            case .medium: 15
            case .large: 20
            }
        }
    }

    public enum Position: String, CaseIterable, Sendable {
        /// Next to the caret, or the mouse when the caret is unknown.
        case caret
        case screenCenter
        case mouse
    }

    public static let opacityRange: ClosedRange<Double> = 0.3...1.0
    public static let durationRange: ClosedRange<TimeInterval> = 0.3...2.0
    public static let maxTextLength = 4
    public static let defaults = PopupStyle(
        enabled: true,
        preset: .standard,
        backgroundColor: nil,
        textColor: nil,
        opacity: 1.0,
        shape: .roundedRect,
        size: .medium,
        position: .caret,
        duration: 0.7,
        koreanText: nil,
        englishText: nil
    )

    public var enabled: Bool
    public var preset: Preset
    /// `#RRGGBB`; nil uses the preset's background. A custom background is always a solid color.
    public var backgroundColor: String?
    /// `#RRGGBB`; nil uses the preset's text color.
    public var textColor: String?
    /// The background's opacity within `opacityRange`; the text stays opaque.
    public var opacity: Double
    public var shape: Shape
    public var size: Size
    public var position: Position
    /// Seconds the popup stays before it fades, within `durationRange`.
    public var duration: TimeInterval
    /// Shown instead of the menu bar label on a switch to Korean; nil follows the label.
    public var koreanText: String?
    /// Shown instead of the menu bar label on a switch to English; nil follows the label.
    public var englishText: String?

    public init(
        enabled: Bool,
        preset: Preset,
        backgroundColor: String?,
        textColor: String?,
        opacity: Double,
        shape: Shape,
        size: Size,
        position: Position,
        duration: TimeInterval,
        koreanText: String?,
        englishText: String?
    ) {
        self.enabled = enabled
        self.preset = preset
        self.backgroundColor = backgroundColor
        self.textColor = textColor
        self.opacity = opacity
        self.shape = shape
        self.size = size
        self.position = position
        self.duration = duration
        self.koreanText = koreanText
        self.englishText = englishText
    }

    /// The text a switch to `mode` shows: the language's own text when set, else the menu bar label.
    /// The English text gains `⇪` with the uppercase lock, as the label does.
    public func text(for mode: InputMode, uppercaseLock: Bool, label: LanguageLabel) -> String {
        let custom = mode == .korean ? koreanText : englishText
        guard let custom else { return label.title(for: mode, uppercaseLock: uppercaseLock) }
        return mode == .english && uppercaseLock ? custom + "⇪" : custom
    }

    public var fill: PopupFill {
        if let color = backgroundColor.flatMap(PopupColor.init(hex:)) { return .color(color) }
        switch preset {
        case .standard: return .material
        case .light: return .color(.white)
        case .dark: return .color(PopupColor(red: 0x26, green: 0x26, blue: 0x26))
        case .accent: return .systemAccent
        }
    }

    public var ink: PopupInk {
        if let color = textColor.flatMap(PopupColor.init(hex:)) { return .color(color) }
        switch preset {
        case .standard: return .label
        case .light: return .color(.black)
        case .dark, .accent: return .color(.white)
        }
    }

    /// A valid `#RRGGBB` (any case) in upper case; anything else is nil.
    public static func validColor(_ value: String?) -> String? {
        value.flatMap(PopupColor.init(hex:))?.hex
    }

    /// Trimmed and cut to `maxTextLength` characters; an empty text is nil.
    public static func validText(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxTextLength))
    }
}

/// The popup's background: the system HUD material, the system accent color, or a solid color.
public enum PopupFill: Equatable, Sendable {
    case material
    case systemAccent
    case color(PopupColor)
}

/// The popup's text color: the system label color (dark and light mode aware) or a fixed color.
public enum PopupInk: Equatable, Sendable {
    case label
    case color(PopupColor)
}

/// An sRGB color with 8-bit components, stored in settings as `#RRGGBB`.
public struct PopupColor: Equatable, Sendable {
    public static let white = PopupColor(red: 255, green: 255, blue: 255)
    public static let black = PopupColor(red: 0, green: 0, blue: 0)

    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Components in 0...1, rounded to the nearest 8-bit value; out-of-range values are clamped.
    public init(sRGBRed red: Double, green: Double, blue: Double) {
        func byte(_ value: Double) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
        self.init(red: byte(red), green: byte(green), blue: byte(blue))
    }

    /// Accepts exactly `#` and six hex digits, in either case.
    public init?(hex: String) {
        guard hex.count == 7, hex.first == "#",
              hex.dropFirst().allSatisfy(\.isHexDigit),
              let value = UInt32(hex.dropFirst(), radix: 16)
        else { return nil }
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    public var hex: String {
        String(format: "#%02X%02X%02X", red, green, blue)
    }

    public var redComponent: Double { Double(red) / 255 }
    public var greenComponent: Double { Double(green) / 255 }
    public var blueComponent: Double { Double(blue) / 255 }
}
