import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        InputRuntime.shared.start()
        LongPressMonitor.start(runtime: .shared)
    }
}
