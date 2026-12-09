import AppKit
import InputMethodKit
import Name7Core

let server = IMKServer(name: InputMethodIdentity.connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)
let delegate = AppDelegate()
let application = NSApplication.shared
application.delegate = delegate
application.run()
