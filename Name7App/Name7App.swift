import SwiftUI

struct Name7App: App {
    var body: some Scene {
        Window("name7 설치", id: "main") {
            InstallerView()
        }
        .windowResizability(.contentSize)
    }
}
