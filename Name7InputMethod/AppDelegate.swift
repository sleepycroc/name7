import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        InputRuntime.shared.start()
        IndicatorController.start(runtime: .shared)
        LongPressMonitor.start(runtime: .shared)
    }

    func applicationWillTerminate(_ notification: Notification) {
        InputRuntime.shared.stop()
    }
}
