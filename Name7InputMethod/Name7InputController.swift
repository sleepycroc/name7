import AppKit
import InputMethodKit

@objc(Name7InputController)
final class Name7InputController: IMKInputController {
    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        false
    }
}
