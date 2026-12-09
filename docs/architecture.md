# Architecture seams

- Layout:
  - `Name7Core/` - local Swift package (`swift-tools-version: 6.0`, platforms macOS 15, Swift 6 language mode), library `Name7Core`, test target `Name7CoreTests` (Swift Testing). Pure logic, no AppKit/InputMethodKit/Carbon, so it runs with `swift test` and in CI without a GUI. ALL unit tests of the project live here (including the pure-logic parts of E, F, G), so no lane adds an Xcode test target; targets use directory-based sources so adding a file never edits `Package.swift`.
  - `name7.xcodeproj` - plain Xcode project with file-system-synchronized folders (adding a Swift file never edits `project.pbxproj`), object version readable by Xcode 26, linking the local package. Two app targets, both ad-hoc signed ("Sign to Run Locally", `CODE_SIGN_IDENTITY = -`), hardened runtime off for v1:
    - `Name7InputMethod` (folder `Name7InputMethod/`): the IME bundle `Name7InputMethod.app`, bundle id `io.github.sleepycroc.inputmethod.name7`, `LSUIElement`, InputMethodKit server.
    - `name7` (folder `Name7App/`): the installer/settings app `name7.app`, bundle id `io.github.sleepycroc.name7`, which embeds `Name7InputMethod.app` in `Contents/Resources` via a copy-files build phase (target dependency on `Name7InputMethod`).
  - Deployment target macOS 15.0 everywhere; no third-party dependencies.
- IME Info.plist (A): exactly one input mode, `tsInputModeCharacterRepertoireKey = [Hang, Latn]`, `TISIntendedLanguage = ko`, `tsInputModeScriptKey = smKorean`, `InputMethodConnectionName = io.github.sleepycroc.inputmethod.name7_Connection`, `InputMethodServerControllerClass = Name7InputController`, NO `TICapsLockLanguageSwitchCapable`.
- Core API - the only contract the IME layer uses:
  - C1: `public struct HangulComposer` - `mutating func input(_ jamo: Jamo) -> ComposeStep` (`ComposeStep { committed: String; composing: String }`), `mutating func backspace() -> Bool` (false when nothing composing), `mutating func flush() -> String`, `var composing: String`. `public enum Dubeolsik { static func jamo(forKeyCode: UInt16, shift: Bool) -> Jamo? }` maps ANSI QWERTY virtual key codes (not characters) to jamo.
  - C2: `public final class SharedInputState` - `mode: InputMode (.korean/.english)`, `uppercaseLock: Bool`, persisted through an injected `UserDefaults` (last mode survives restart), `addObserver(_:) -> ObservationToken` firing `StateChange { mode, uppercaseLock, reason }` with `reason` in `.capsLockTap / .capsLockLongPress / .restored`.
  - C2: `public struct KeyEngine` (one per controller, own `HangulComposer`, sharing one `SharedInputState`) with the single entry point `mutating func handle(_ event: EngineEvent) -> EngineOutput`.
    - `EngineEvent`: `.key(keyCode: UInt16, characters: String, modifiers: KeyModifiers)`, `.capsLockTap`, `.capsLockLongPress`, `.commit` (click, focus loss, app switch, deactivate).
    - `EngineOutput`: `insert: String` (text to commit), `marked: String?` (nil = clear marked text), `passThrough: Bool` (let the app handle the original event).
    - Every key, Caps Lock signal and commit request goes through `handle`; stage 2 (auto conversion) later hooks word boundaries here.
  - E (pure part): `public enum PopupPlacement { static func frame(size:, caret:, visibleFrame:) -> CGRect }`.
  - F (pure part): `public struct CapsPressClassifier` - feeds press/release timestamps, returns `.tap` / `.longPress` given a threshold.
  - G (pure part): `public struct InstallPlan` - given `{ registered: Bool, enabled: Bool, selected: Bool, bundleInstalled: Bool, bundleVersionMatches: Bool }` returns the ordered steps to run (copy, register, enable, select) so each step runs only when needed.
- IME process (A creates the files, D fills them):
  - `Name7InputMethod/main.swift` starts `IMKServer` and `NSApplication` with `AppDelegate`.
  - `Name7InputMethod/AppDelegate.swift` - created by A with an empty `applicationDidFinishLaunching`; D adds `InputRuntime.shared` start-up; E adds exactly one line `IndicatorController.start(runtime: .shared)`; F adds exactly one line `LongPressMonitor.start(runtime: .shared)`.
  - `InputRuntime` (D, `Name7InputMethod/InputRuntime.swift`, `@MainActor`, `static let shared`): the single per-process owner of `state: SharedInputState`, `weak var activeController: Name7InputController?`, `func caretRect() -> NSRect?` (via the active client's `attributes(forCharacterIndex:lineHeightRectangle:)`), `func send(_ event: EngineEvent)` (routes to the active controller's engine and applies its output; with no active controller it applies the state-only effect, e.g. `.capsLockLongPress` still toggles `uppercaseLock` via `state`), and `let menu: NSMenu` returned by every controller's `menu()`. E uses only `state` + `caretRect()`; F uses only `send(.capsLockLongPress)` and appends its item to `menu`.
- Installer (G) is independent of the engine: it only copies/registers the IME bundle built by A, with its decision logic in `InstallPlan`.

## Caps Lock strategy (D, chosen in #6, tap edge fixed in #20)

A Caps Lock key `flagsChanged` event (keyCode 57) is one `.capsLockTap` only when it is the press edge: `CapsLockEdge` (Name7Core) classifies it by `CGEventSource.keyState(.hidSystemState, key: 57)` at handling time (no permission prompt), whichever way the system lock went. After every keyCode-57 event the IME turns the system lock off with `IOHIDSetModifierLockState` (IOHIDSystem parameter connection, no permission prompt). The lock also gets turned off when the IME activates and whenever another `flagsChanged` event shows it on. macOS reports lock changes made through IOKit as `flagsChanged` with keyCode 255, so the reset never counts as a tap. Other `flagsChanged` events (Shift and the other modifiers) pass through untouched and never reach the engine.

Why the press edge (#20): on macOS 26.6 a physical tap often arrives as two keyCode-57 events 90-110 ms apart, `lock=true` on the press and `lock=false` around the release (user's log: 04:59:19.094 / 19.180, 30.477 / 30.579, 31.261 / 31.372, 31.992 / 32.098); other taps arrive as one event. Counting every event, as #6 did, toggled twice on those taps and left the mode unchanged. The lock flag cannot tell the edges apart, because a fast press that lands before the previous reset reports `lock=false` too, so only the physical key state decides. The `capslock` log line records `lock=`, `down=` and `tap`/`ignored` for every keyCode-57 event.

Measured in #6 on macOS 26.6 in TextEdit (before the #20 press-edge rule). Each tap was emulated the way the keyboard driver does it: a keyCode-57 `flagsChanged` event carrying the toggled lock state, then the HID lock set to that state. Each row is a burst of 20 taps, counted from the `capslock` os_log category:

| Strategy | Tap interval | Taps handled / mode toggles | System lock after the burst | Lock reset after a tap (median / max) |
|---|---|---|---|---|
| (a) toggle on every keyCode-57 event | 50, 100, 200 ms | 20 / 20 | follows the tap count: ON after a burst that started ON, ON after any odd count | never reset |
| (b) as specified: toggle only when the lock turns on, then reset it | 30 ms | 19 / 19 | OFF | 12 / 26 ms |
| (b) as specified | 50 ms | 19 / 19 and 20 / 20 | OFF | 13-15 / 30-36 ms |
| (b) as specified | 100, 200 ms | 20 / 20 | OFF | 14 / 50-64 ms |
| chosen: every keyCode-57 event toggles, then reset | 30 ms | 20 / 20 | OFF | 11 / 18 ms |
| chosen | 50 ms (3 runs) | 20 / 20 each | OFF | 13-17 / 20-74 ms |
| chosen | 100, 200 ms | 20 / 20 | OFF | 13-14 / 46-51 ms |

Strategy (a) leaves the lock ON half the time, so text typed into fields that bypass the IME (password fields) comes out uppercase. Strategy (b) as specified drops a tap that lands before the previous reset has taken effect: that tap turns the lock off instead of on. The chosen rule counts that tap too and still keeps the lock off.

## Long-press uppercase lock (F, chosen in #8)

The input menu item "길게 눌러 대문자 고정" (`LongPressMonitor`, off by default, stored as `longPressUppercaseLock` in the IME's defaults) turns the feature on. While it is off, no IOHID access call runs, so the Input Monitoring prompt never appears. Turning it on calls `IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)`. While it is on and access is granted, an `IOHIDManager` on the main run loop receives only the keyboard Caps Lock usage, and `CapsPressClassifier` turns each press/release pair into `.tap` or `.longPress` using the HID timestamps.

- Threshold: 0.5 s (Gureum's value), measured from press to release, so the long press is decided when the key is released.
- A `.longPress` hops to the main queue and calls `InputRuntime.shared.send(.capsLockLongPress)`. The same physical press already produced exactly one `.capsLockTap` on its press edge (`CapsLockEdge`, #20), and `SharedInputState` undoes that tap's mode toggle and toggles `uppercaseLock`. The release-edge keyCode-57 event is ignored by the controller, so it neither toggles the mode nor ends the pending press. Any key or commit between the tap and the release ends the press, so the long press then only toggles `uppercaseLock`. The HID path never toggles the mode itself, so it cannot double-toggle with the tap.
- A repeated press restarts the open press, and a release without a press is ignored, so duplicate reports from one keyboard never produce an extra long press.
- InputMethodKit sends input menu selectors to the input controller, so the item's action, `toggleLongPressUppercaseLock(_:)`, is a `Name7InputController` method declared next to `LongPressMonitor`.
