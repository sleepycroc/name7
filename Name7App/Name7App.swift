import SwiftUI

struct Name7App: App {
    init() {
        SettingsModel.recordAppPath()
    }

    var body: some Scene {
        Window("name7", id: "main") {
            SettingsWindow()
        }
        .windowResizability(.contentSize)
    }
}
