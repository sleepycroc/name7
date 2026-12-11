import AppKit
import InputMethodKit
import Name7Core

if CommandLine.arguments.dropFirst().first == InputMethodIdentity.restoreCapsLockArgument {
    let capsLock = SystemCapsLock()
    capsLock.unmapCapsLockKey()
    capsLock.set(on: false)
    Log.capsLock.notice("restore: removed name7's caps lock mapping and turned the lock off")
    exit(0)
}

let server = IMKServer(name: InputMethodIdentity.connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)
let delegate = AppDelegate()
let application = NSApplication.shared
application.delegate = delegate
application.run()
