import AppKit
import Name7Core
import SwiftUI

/// The 전환 팝업 pane: every popup setting, a live preview drawn like the input method's popup, and
/// "실제로 띄워 보기", which has the running input method show the real popup once.
struct PopupSettingsView: View {
    @State private var model = SettingsModel()

    private var popup: PopupStyle { model.settings.popup }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Form {
                Section {
                    Toggle("전환 팝업 보기", isOn: binding(\.enabled))
                }

                Section("모양") {
                    Picker("프리셋", selection: presetBinding) {
                        ForEach(PopupStyle.Preset.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    ColorPicker("배경색", selection: colorBinding(\.backgroundColor, current: popup.fill.nsColor),
                                supportsOpacity: false)
                    ColorPicker("글자색", selection: colorBinding(\.textColor, current: popup.ink.nsColor),
                                supportsOpacity: false)
                    Button("프리셋 색으로 되돌리기") {
                        model.update {
                            $0.popup.backgroundColor = nil
                            $0.popup.textColor = nil
                        }
                    }
                    .disabled(popup.backgroundColor == nil && popup.textColor == nil)
                    LabeledContent("불투명도") {
                        HStack {
                            Slider(value: roundedBinding(\.opacity), in: PopupStyle.opacityRange, step: 0.05)
                            Text("\(Int((popup.opacity * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                    Picker("모양", selection: binding(\.shape)) {
                        ForEach(PopupStyle.Shape.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("크기", selection: binding(\.size)) {
                        ForEach(PopupStyle.Size.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .disabled(!popup.enabled)

                Section("위치와 시간") {
                    Picker("위치", selection: binding(\.position)) {
                        ForEach(PopupStyle.Position.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    LabeledContent("표시 시간") {
                        HStack {
                            Slider(value: roundedBinding(\.duration), in: PopupStyle.durationRange, step: 0.1)
                            Text(String(format: "%.1f초", popup.duration))
                                .monospacedDigit()
                                .frame(width: 40, alignment: .trailing)
                        }
                    }
                }
                .disabled(!popup.enabled)

                Section {
                    PopupTextField(
                        title: "한국어",
                        prompt: model.settings.languageLabel.title(for: .korean, uppercaseLock: false),
                        stored: popup.koreanText
                    ) { text in model.update { $0.popup.koreanText = text } }
                    PopupTextField(
                        title: "영어",
                        prompt: model.settings.languageLabel.title(for: .english, uppercaseLock: false),
                        stored: popup.englishText
                    ) { text in model.update { $0.popup.englishText = text } }
                } header: {
                    Text("표시 글자")
                } footer: {
                    Text("비워 두면 메뉴 막대 표시를 따릅니다. 최대 \(PopupStyle.maxTextLength)자입니다. 길게 누를 때의 \"대문자 고정 켬/끔\"은 바뀌지 않습니다.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .disabled(!popup.enabled)

                Section {
                    Button("실제로 띄워 보기") { model.previewPopup() }
                        .disabled(!popup.enabled)
                } footer: {
                    Text("name7이 실행 중일 때 화면에 나타납니다.")
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .frame(width: 440)

            PopupPreview(settings: model.settings)
                .frame(width: 220)
        }
        .onAppear { model.reload() }
        .onReceive(DistributedNotificationCenter.default().publisher(
            for: Notification.Name(SettingsDomain.changedNotification)
        )) { _ in
            model.reload()
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<PopupStyle, Value>) -> Binding<Value> {
        Binding(
            get: { model.settings.popup[keyPath: keyPath] },
            set: { value in model.update { $0.popup[keyPath: keyPath] = value } }
        )
    }

    /// Rounded to hundredths, so the stored value reads as the slider shows it.
    private func roundedBinding(_ keyPath: WritableKeyPath<PopupStyle, Double>) -> Binding<Double> {
        Binding(
            get: { model.settings.popup[keyPath: keyPath] },
            set: { value in model.update { $0.popup[keyPath: keyPath] = (value * 100).rounded() / 100 } }
        )
    }

    /// Picking a preset also drops the custom colors, so 기본 brings the blurred material back.
    private var presetBinding: Binding<PopupStyle.Preset> {
        Binding(
            get: { model.settings.popup.preset },
            set: { preset in
                model.update {
                    $0.popup.preset = preset
                    $0.popup.backgroundColor = nil
                    $0.popup.textColor = nil
                }
            }
        )
    }

    /// Shows the color in use; a pick stores it as `#RRGGBB`.
    private func colorBinding(_ keyPath: WritableKeyPath<PopupStyle, String?>, current: NSColor) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: current) },
            set: { color in
                guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                let hex = PopupColor(
                    sRGBRed: Double(srgb.redComponent), green: Double(srgb.greenComponent),
                    blue: Double(srgb.blueComponent)
                ).hex
                model.update { $0.popup[keyPath: keyPath] = hex }
            }
        )
    }

}

/// A per-language popup text. The field keeps what is typed (spaces between characters, Korean still being
/// composed) and stores the trimmed, 4-character value only when the edit ends: Return, losing focus, or
/// leaving the pane. While it is not being edited it shows the stored value.
private struct PopupTextField: View {
    let title: String
    let prompt: String
    let stored: String?
    let save: (String?) -> Void

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(title, text: $text, prompt: Text(prompt))
            .focused($focused)
            .onSubmit(endEdit)
            .onChange(of: focused) { _, isFocused in
                if !isFocused { endEdit() }
            }
            .onChange(of: stored) { _, newValue in
                if !focused { text = newValue ?? "" }
            }
            .onAppear { text = stored ?? "" }
            .onDisappear(perform: endEdit)
    }

    private func endEdit() {
        let value = PopupStyle.validText(text)
        save(value)
        text = value ?? ""
    }
}

/// The popup as the input method draws it, for both languages and a long press.
private struct PopupPreview: View {
    let settings: Name7Core.Settings

    private var style: PopupStyle { settings.popup }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("미리보기")
                .font(.headline)
            VStack(spacing: 14) {
                bubble(style.text(for: .korean, uppercaseLock: false, label: settings.languageLabel))
                bubble(style.text(for: .english, uppercaseLock: false, label: settings.languageLabel))
                bubble("대문자 고정 켬")
            }
            .frame(maxWidth: .infinity, minHeight: 180)
            .padding(.vertical, 12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .opacity(style.enabled ? 1 : 0.35)
        }
        .padding(20)
    }

    /// Measured with the same label the input method uses, so the size and shape match the real popup.
    private func bubble(_ text: String) -> some View {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: style.size.fontSize, weight: .semibold)
        let layout = PopupLayout(fitting: label.fittingSize, shape: style.shape)
        return Text(text)
            .font(.system(size: style.size.fontSize, weight: .semibold))
            .foregroundStyle(Color(nsColor: style.ink.nsColor))
            .frame(width: layout.size.width, height: layout.size.height)
            .background { fill.opacity(style.opacity) }
            .clipShape(RoundedRectangle(cornerRadius: layout.cornerRadius))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
    }

    @ViewBuilder private var fill: some View {
        switch style.fill {
        case .material: HUDMaterial()
        case .systemAccent: Color(nsColor: .controlAccentColor)
        case .color(let color): Color(nsColor: color.nsColor)
        }
    }
}

/// The input method's popup background: the HUD material, following dark and light mode.
private struct HUDMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private extension PopupFill {
    /// The color the color well shows; the material has none, so it shows the window background.
    var nsColor: NSColor {
        switch self {
        case .material: .windowBackgroundColor
        case .systemAccent: .controlAccentColor
        case .color(let color): color.nsColor
        }
    }
}

private extension PopupInk {
    var nsColor: NSColor {
        switch self {
        case .label: .labelColor
        case .color(let color): color.nsColor
        }
    }
}

private extension PopupColor {
    var nsColor: NSColor {
        NSColor(srgbRed: redComponent, green: greenComponent, blue: blueComponent, alpha: 1)
    }
}

private extension PopupStyle.Preset {
    var title: String {
        switch self {
        case .standard: "기본"
        case .light: "밝게"
        case .dark: "어둡게"
        case .accent: "강조색"
        }
    }
}

private extension PopupStyle.Shape {
    var title: String {
        switch self {
        case .roundedRect: "둥근 사각형"
        case .pill: "알약"
        case .circle: "원"
        }
    }
}

private extension PopupStyle.Size {
    var title: String {
        switch self {
        case .small: "작게"
        case .medium: "보통"
        case .large: "크게"
        }
    }
}

private extension PopupStyle.Position {
    var title: String {
        switch self {
        case .caret: "커서 옆"
        case .screenCenter: "화면 가운데"
        case .mouse: "마우스 옆"
        }
    }
}
