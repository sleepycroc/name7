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
                    off: installer.status.needsManualAdd ? "직접 추가 필요" : "없음"
                )
                statusRow("현재 입력 소스", installer.status.selected, on: "name7 선택됨", off: "다른 입력 소스")
            }

            if installer.status.needsManualAdd {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("macOS는 사용자가 시스템 설정에서 직접 추가한 입력기만 입력 메뉴에 보여 줍니다.")
                            .fixedSize(horizontal: false, vertical: true)
                        Text("""
                        1. 아래 키보드 설정 열기를 누릅니다.
                        2. 텍스트 입력의 입력 소스 옆 편집…을 누릅니다.
                        3. 목록에 name7이 있으면 name7을 고르고 −를 눌러 뺍니다.
                        4. 왼쪽 아래 +를 누르고 한국어에서 name7을 고른 뒤 추가를 누릅니다.
                        """)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("추가하면 이 앱이 name7을 바로 선택합니다.")
                            .foregroundStyle(.secondary)
                        Button("키보드 설정 열기") { installer.openInputSourceSettings() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("입력 메뉴에 name7을 추가해 주세요", systemImage: "plus.circle.fill")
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
