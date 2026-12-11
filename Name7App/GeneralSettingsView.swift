import Name7Core
import SwiftUI

struct GeneralSettingsView: View {
    @State private var model = SettingsModel()
    @State private var confirmingReset = false

    var body: some View {
        Form {
            Section {
                Toggle("길게 눌러 대문자 고정", isOn: longPressBinding)
                LabeledContent("판정 시간") {
                    HStack {
                        Slider(value: thresholdBinding, in: Settings.thresholdRange, step: 0.05)
                        Text(String(format: "%.2f초", model.settings.longPressThreshold))
                            .monospacedDigit()
                    }
                }
                .disabled(!model.settings.longPressUppercaseLock)
            } footer: {
                Text("Caps Lock을 이 시간 이상 누르고 있으면 대문자 고정이 바뀝니다. 권한은 필요 없습니다.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                Picker("메뉴 막대 표시", selection: labelBinding) {
                    ForEach(LanguageLabel.allCases, id: \.self) { label in
                        Text(Self.pairTitle(label)).tag(label)
                    }
                }
            }

            if model.capsLockKeyboardsSkipped > 0 {
                Section {
                    Label(
                        "Caps Lock이 다른 키 매핑에 쓰이고 있는 키보드가 있어, 그 키보드에서는 Caps Lock으로 한/영이 바뀌지 않습니다.",
                        systemImage: "info.circle"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                Button("모든 설정 초기화") { confirmingReset = true }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .confirmationDialog("모든 설정을 초기화할까요?", isPresented: $confirmingReset) {
            Button("초기화", role: .destructive) { model.reset() }
        } message: {
            Text("설정이 기본값으로 돌아갑니다. 마지막 한/영 상태와 설치 정보는 그대로 둡니다.")
        }
        .onAppear { model.reload() }
        .onReceive(DistributedNotificationCenter.default().publisher(
            for: Notification.Name(SettingsDomain.changedNotification)
        )) { _ in
            model.reload()
        }
    }

    private var longPressBinding: Binding<Bool> {
        Binding(
            get: { model.settings.longPressUppercaseLock },
            set: { isOn in model.update { $0.longPressUppercaseLock = isOn } }
        )
    }

    /// Rounded to the slider's 0.05 s steps, so the stored value reads as shown.
    private var thresholdBinding: Binding<Double> {
        Binding(
            get: { model.settings.longPressThreshold },
            set: { seconds in model.update { $0.longPressThreshold = (seconds * 100).rounded() / 100 } }
        )
    }

    private var labelBinding: Binding<LanguageLabel> {
        Binding(
            get: { model.settings.languageLabel },
            set: { label in model.update { $0.languageLabel = label } }
        )
    }

    private static func pairTitle(_ label: LanguageLabel) -> String {
        "\(label.title(for: .korean, uppercaseLock: false)) / \(label.title(for: .english, uppercaseLock: false))"
    }
}
