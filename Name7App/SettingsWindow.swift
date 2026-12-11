import SwiftUI

enum SettingsPane: CaseIterable, Hashable {
    case general
    case install

    var title: String {
        switch self {
        case .general: "일반"
        case .install: "설치"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .install: "square.and.arrow.down"
        }
    }
}

/// The name7 window: a sidebar of panes, opening on 설치 until the input method is installed.
struct SettingsWindow: View {
    @State private var selection: SettingsPane? = Installer.isBundleInstalled ? .general : .install

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, id: \.self, selection: $selection) { pane in
                Label(pane.title, systemImage: pane.systemImage)
            }
            .navigationSplitViewColumnWidth(160)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            switch selection ?? .general {
            case .general: GeneralSettingsView()
            case .install: InstallerView()
            }
        }
        .frame(minHeight: 420)
    }
}
