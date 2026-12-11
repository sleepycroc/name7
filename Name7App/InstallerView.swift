import AppKit
import Carbon
import SwiftUI

struct InstallerView: View {
    @State private var installer = Installer()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("name7 입력기")
                .font(.title2.bold())
            Text("name7을 쓰는 동안 Caps Lock은 한/영 전환 키로 바뀝니다. 다른 입력 소스로 바꾸면 원래대로 돌아옵니다.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                statusRow("입력기 파일", installer.status.bundleInstalled, on: "설치됨", off: "없음")
                statusRow("입력 소스 등록", installer.status.registered, on: "등록됨", off: "등록 안 됨")
                statusRow("입력 소스 켜짐", installer.status.enabled, on: "켜짐", off: "꺼짐")
            }

            if installer.status.showsMenuGuide {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("메뉴 막대의 입력 메뉴에서 name7을 고르면 바로 쓸 수 있습니다. 한/영은 메뉴 막대의 name7 항목(한 / A)에 보입니다. macOS는 시스템 설정에서 직접 추가한 입력기만 입력 메뉴에 보여 줍니다.")
                            .fixedSize(horizontal: false, vertical: true)
                        Text("입력 메뉴에 name7이 보이지 않으면:")
                        Text("""
                        1. 시스템 설정이 열려 있었다면 닫습니다.
                        2. 아래 키보드 설정 열기를 누릅니다.
                        3. 텍스트 입력의 입력 소스 옆 편집…을 누릅니다.
                        4. 목록에 name7이 있는데 입력 메뉴에는 없으면 name7을 고르고 −를 눌러 뺍니다.
                        5. 왼쪽 아래 +를 누르고 한국어에서 name7을 고른 뒤 추가를 누릅니다.
                        6. 메뉴 막대의 입력 메뉴에서 name7을 고릅니다.
                        """)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("키보드 설정 열기") { installer.openInputSourceSettings() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("입력 메뉴에서 name7 고르기", systemImage: "keyboard")
                }
            }

            if installer.status.capsLockRomanSwitchOn {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("시스템 옵션 \"Caps Lock 키로 ABC 입력 소스 전환\"이 켜져 있습니다. 이 옵션이 켜져 있으면 name7의 Caps Lock 한/영 전환과 겹칩니다.")
                            .fixedSize(horizontal: false, vertical: true)
                        Text("키보드 설정 > 텍스트 입력 > 입력 소스 편집…에서 이 옵션을 끄세요.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("키보드 설정 열기") { installer.openInputSourceSettings() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("Caps Lock 옵션을 꺼 주세요", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }

            if let message = installer.message {
                Text(message)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Button("제거") { installer.remove() }
                Spacer()
                Button("설치") { installer.install() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            installer.refresh()
        }
        .onReceive(DistributedNotificationCenter.default().publisher(
            for: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        )) { _ in
            installer.refresh()
        }
        .onReceive(DistributedNotificationCenter.default().publisher(
            for: Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String)
        )) { _ in
            installer.refresh()
        }
    }

    private func statusRow(_ title: String, _ isOn: Bool, on: String, off: String) -> some View {
        HStack {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isOn ? .green : .secondary)
            Text(title)
            Spacer()
            Text(isOn ? on : off)
                .foregroundStyle(.secondary)
        }
    }
}
