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

## Installer and the input menu (#16)

Every TIS call runs in a fresh child process (`name7 --input-source status|register|enable|select [id]|disable`), because a process that was running when the source got registered keeps a frozen view. The writing commands (`enable`, `select`, `disable`) wait for the matching TIS distributed notification (at most 2 s) before they exit, so the change outlives the process.

Verified cause: macOS 26 lists a user-level input method (`~/Library/Input Methods`) in the menu-bar input menu only after the user adds it in System Settings. `TISRegisterInputSource` and `TISEnableInputSource` return `noErr`, TIS then reports the source as enabled and selectable, `AppleEnabledThirdPartyInputSources` in `com.apple.inputsources` holds it, System Settings lists it under input sources, and a selection is accepted, yet the input menu leaves it out and the selection falls back to another source. The menu matches `AppleEnabledInputSources` in `com.apple.HIToolbox`: an Apple mode whose method entry is missing there (Pinyin) is left out too. So `status` reports `listed` (both our method and mode entries are in that list), and the installer counts name7 as enabled and selected only when it is listed.

The System Settings "Allow" sheet that an enable can queue did not help: it appeared only for some requesting apps, at most once per app, and never for name7 after earlier QA. Other projects report the same: on macOS 26 enabling from code only leads to the Keyboard pane and the user has to add the source ([Keyman #16704](https://github.com/keymanapp/keyman/issues/16704)); the sheet is drawn from a system-wide cache that only a root registration in `/Library/Input Methods` updates, so a user-level install gets no prompt although `TISEnableInputSource` succeeds ([obadh-macos](https://github.com/unmukto-org/obadh-macos)); see also the [TIS enable/disable notes](https://github.com/themrsung/keyboard-troubleshooting/blob/main/macos-input-method/tis-enable-disable/README.md).

Verified fix on macOS 26.6 (computer use plus the user's click): System Settings > 키보드 > 텍스트 입력 > 입력 소스 편집…, select name7 and remove it with −, then + > 한국어 > name7 > 추가. The input menu then lists ABC, name7, 두벌식 and name7 can be selected. The installer therefore keeps no-admin user-level installation and, while name7 is installed and registered but not listed, shows these steps with a 키보드 설정 열기 button that opens the Keyboard pane. It re-reads the state in a fresh process whenever the enabled or selected input sources change or the app becomes active; once name7 is listed it selects name7 and shows `설치했습니다`. `설치했습니다` appears only when a fresh read confirms all four rows; otherwise the view shows the step that is missing.

Experiments on macOS 26.6 (ad-hoc signed Debug build, menu read through the TextInputMenuAgent AX tree and checked against a screenshot):

| Experiment | TIS (fresh process) | Listed in `AppleEnabledInputSources` | Input menu | Approval sheet |
|---|---|---|---|---|
| Installer as before: register, enable, select each in a CLI child | enabled, selected | no | ABC, 두벌식 (checked) | none |
| Register, enable, select in one LaunchServices-launched GUI process, alive 2 s | enabled, selected | no | unchanged | none (source was already enabled) |
| Disable then enable in one GUI process | enabled | no | unchanged | yes, names the calling app |
| Disable then enable in one LaunchServices-launched CLI process | enabled | no | unchanged | yes |
| `TextInputMenuAgent` restarted (SIGTERM, launchd relaunches it) | enabled | no | unchanged | - |
| Select flip-flop (select ours, then the previous source) from a GUI process | select returns 0, current unchanged | no | unchanged | - |
| Disable from a short-lived CLI child | disabled right after, enabled again later | no | unchanged | pending sheet withdrawn |
| New installer, 설치 pressed three times | enabled, one source each (no duplicates) | no | unchanged | none for name7; view showed the missing step instead of 설치했습니다 |
| Disable then enable the method only, then the mode and method, from an app that had a sheet before | enabled | no | unchanged | none |
| User removes name7 (−) and adds it again (+ > 한국어 > name7 > 추가) in 입력 소스 편집… | enabled | yes | ABC, name7, 두벌식; name7 selectable | - |

No signing identity is installed on the test Mac, so a signed build was not compared.

## Caps Lock strategy (D, chosen in #6)

Every Caps Lock key `flagsChanged` event (keyCode 57) is one `.capsLockTap`, whichever way the system lock went, and the IME then turns the system lock off with `IOHIDSetModifierLockState` (IOHIDSystem parameter connection, no permission prompt). The lock also gets turned off when the IME activates and whenever another `flagsChanged` event shows it on. macOS reports lock changes made through IOKit as `flagsChanged` with keyCode 255, so the reset never counts as a tap. Other `flagsChanged` events (Shift and the other modifiers) pass through untouched and never reach the engine.

Measured on macOS 26.6 in TextEdit. Each tap was emulated the way the keyboard driver does it: a keyCode-57 `flagsChanged` event carrying the toggled lock state, then the HID lock set to that state. Each row is a burst of 20 taps, counted from the `capslock` os_log category:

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
