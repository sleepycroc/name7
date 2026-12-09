import AppKit
import Carbon
import SwiftUI

struct InstallerView: View {
    @State private var installer = Installer()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("name7 입력기")
                .font(.title2.bold())

            VStack(alignment: .leading, spacing: 6) {
                statusRow("입력기 파일", installer.status.bundleInstalled, on: "설치됨", off: "없음")
                statusRow("입력 소스 등록", installer.status.registered, on: "등록됨", off: "등록 안 됨")
                statusRow(
                    "입력 메뉴에 표시", installer.status.listed, on: "표시됨",
                    off: installer.status.awaitsApproval ? "macOS 허용 필요" : "꺼짐"
                )
                statusRow("현재 입력 소스", installer.status.selected, on: "name7 선택됨", off: "다른 입력 소스")
            }

            if installer.status.awaitsApproval {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("macOS는 사용자가 허용한 입력기만 입력 메뉴에 보여 줍니다. 키보드 설정에 뜬 'name7을(를) 활성화하도록 허용하겠습니까?'에서 허용을 누르면 name7을 선택합니다.")
                            .fixedSize(horizontal: false, vertical: true)
                        Button("키보드 설정 열기") { installer.openInputSourceSettings() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("macOS의 허용이 필요합니다", systemImage: "hand.raised.fill")
                        .foregroundStyle(.orange)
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
