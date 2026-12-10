# Architecture seams

- Layout:
  - `Name7Core/` - local Swift package (`swift-tools-version: 6.0`, platforms macOS 15, Swift 6 language mode), library `Name7Core`, test target `Name7CoreTests` (Swift Testing). Pure logic, no AppKit/InputMethodKit/Carbon, so it runs with `swift test` and in CI without a GUI. ALL unit tests of the project live here (including the pure-logic parts of E, F, G), so no lane adds an Xcode test target; targets use directory-based sources so adding a file never edits `Package.swift`.
  - `name7.xcodeproj` - plain Xcode project with file-system-synchronized folders (adding a Swift file never edits `project.pbxproj`), object version readable by Xcode 26, linking the local package. Two app targets, both ad-hoc signed ("Sign to Run Locally", `CODE_SIGN_IDENTITY = -`), hardened runtime off for v1:
    - `Name7InputMethod` (folder `Name7InputMethod/`): the IME bundle `Name7InputMethod.app`, bundle id `io.github.sleepycroc.inputmethod.name7`, `LSUIElement`, InputMethodKit server.
    - `name7` (folder `Name7App/`): the installer/settings app `name7.app`, bundle id `io.github.sleepycroc.name7`, which embeds `Name7InputMethod.app` in `Contents/Resources` via a copy-files build phase (target dependency on `Name7InputMethod`).
  - Deployment target macOS 15.0 everywhere; no third-party dependencies.
- IME Info.plist (A): exactly one input mode, `…name7.korean` (`InputMethodIdentity.inputModeIdentifier`, named name7, icon `InputModeIcon.tiff`) covering every language, `tsInputModeCharacterRepertoireKey = [Hang, Latn]`, `TISIntendedLanguage = ko`, `tsInputModeScriptKey = smKorean`, `InputMethodConnectionName = io.github.sleepycroc.inputmethod.name7_Connection`, `InputMethodServerControllerClass = Name7InputController`, NO `TICapsLockLanguageSwitchCapable`.
- Core API - the only contract the IME layer uses:
  - C1: `public struct HangulComposer` - `mutating func input(_ jamo: Jamo) -> ComposeStep` (`ComposeStep { committed: String; composing: String }`), `mutating func backspace() -> Bool` (false when nothing composing), `mutating func flush() -> String`, `var composing: String`. `public enum Dubeolsik { static func jamo(forKeyCode: UInt16, shift: Bool) -> Jamo? }` maps ANSI QWERTY virtual key codes (not characters) to jamo.
  - C2: `public final class SharedInputState` - `mode: InputMode (.korean/.english)`, `uppercaseLock: Bool`, persisted through an injected `UserDefaults` (last mode survives restart), `addObserver(_:) -> ObservationToken` firing `StateChange { mode, uppercaseLock, reason }` with `reason` in `.capsLockTap / .capsLockLongPress / .menuPick / .restored`.
  - C2: `public struct KeyEngine` (one per controller, own `HangulComposer`, sharing one `SharedInputState`) with the single entry point `mutating func handle(_ event: EngineEvent) -> EngineOutput`.
    - `EngineEvent`: `.key(keyCode: UInt16, characters: String, modifiers: KeyModifiers)`, `.capsLockTap`, `.capsLockLongPress`, `.selectMode(InputMode)` (a pick in name7's menu), `.commit` (click, focus loss, app switch, deactivate).
    - `EngineOutput`: `insert: String` (text to commit), `marked: String?` (nil = clear marked text), `passThrough: Bool` (let the app handle the original event).
    - Every key, Caps Lock signal and commit request goes through `handle`; stage 2 (auto conversion) later hooks word boundaries here.
  - E (pure part): `public enum PopupPlacement { static func frame(size:, caret:, visibleFrame:) -> CGRect }`.
  - F (pure part): `public struct CapsPressClassifier` - feeds press/release timestamps, returns `.tap` / `.longPress` given a threshold, and `reachedThreshold(ofPressAt:)` decides a long press while the key is still down.
  - G (pure part): `public struct InstallPlan` - given `{ registered: Bool, enabled: Bool, selected: Bool, bundleInstalled: Bool, bundleVersionMatches: Bool }` returns the ordered steps to run (copy, register, enable, select) so each step runs only when needed.
- IME process (A creates the files, D fills them):
  - `Name7InputMethod/main.swift` starts `IMKServer` and `NSApplication` with `AppDelegate`.
  - `Name7InputMethod/AppDelegate.swift` - created by A with an empty `applicationDidFinishLaunching`; D adds `InputRuntime.shared` start-up; E adds exactly one line `IndicatorController.start(runtime: .shared)`; F adds exactly one line `LongPressMonitor.start(runtime: .shared)`.
  - `InputRuntime` (D, `Name7InputMethod/InputRuntime.swift`, `@MainActor`, `static let shared`): the single per-process owner of `state: SharedInputState`, `weak var activeController: Name7InputController?`, `func caretRect() -> NSRect?` (via the active client's `attributes(forCharacterIndex:lineHeightRectangle:)`), `func send(_ event: EngineEvent)` (routes to the active controller's engine and applies its output; with no active controller it applies the state-only effect, e.g. `.capsLockLongPress` still toggles `uppercaseLock` via `state`), and `let menu: NSMenu`, the menu of name7's menu bar item. E owns that item, fills the menu's language part and sends `.selectMode`; F sends `.capsLockLongPress` and appends its item to `menu`.
- Installer (G) is independent of the engine: it only copies/registers the IME bundle built by A, with its decision logic in `InstallPlan`.

## Language in name7's menu bar item (#36)

The languages live inside the one input mode: `InputMode` (Name7Core) is their list, and Caps Lock only changes the engine state, never the macOS input source. name7's menu bar item (`IndicatorController`, an `NSStatusItem`) shows the current language as `한` / `A` / `A⇪` and carries name7's menu (`InputRuntime.menu`): one item per `InputMode` with a checkmark on the current one, then the options features add (the long-press uppercase lock). Picking a language sends `.selectMode`, which commits the composition and switches the shared state (reason `.menuPick`); picking the current one changes nothing. The item is visible only while name7 is the selected input source: it reads the current source at start and on every `kTISNotifySelectedKeyboardInputSourceChanged` distributed notification. The input menu itself lists name7 once and carries no name7 commands (the controller offers no `menu()`). Adding a language means a new case, its menu title and its branch in `KeyEngine`; nothing changes for macOS or the installer.

Why not one input mode per language (tried in #34, PR #35, undone here): the input menu shows the selected mode's icon and name, so #35 made each language a mode and switched it with `selectMode` on every Caps Lock tap. In daily use that made macOS show its own input-source bubble under the caret on every tap (next to name7's popup), flipped the menu bar twice on a long press (the press switches, the release undoes it), listed name7 twice in the input menu, and every new language needed its own approval in System Settings. What macOS 26.6 did when that second mode was added to an installed name7:

- TIS lists a new mode only after the bundle is registered again.
- `TISEnableInputSource` on the new mode returns `noErr` but leaves it disabled: macOS enables a third-party mode only once the user has added it in System Settings (`com.apple.inputsources` `AppleEnabledThirdPartyInputSources` lists the approved method and modes). Enabling from a LaunchServices-launched process and disabling then enabling the method raised no approval sheet.
- The add sheet of the Keyboard pane is drawn from a per-app cache (`$(getconf DARWIN_USER_CACHE_DIR)com.apple.Keyboard-Settings.extension/com.apple.IntlDataCache.le*`) built the first time the pane ran, so the new mode was missing from it until that cache was removed. A System Settings process that was already running keeps its old list, like any process that was running when the source got registered.
- The menu-bar input menu (TextInputMenuAgent) kept the old icon, name and even the old IME's command menu until it restarted.

So after copying a new bundle the installer terminates TextInputMenuAgent (launchd relaunches it) and removes the Keyboard pane's cache. Installing over #35 dropped the `.english` mode from TIS; the installer's enable step also turns off any name7 source other than the method and its one mode, so the input menu lists name7 once.

## Installer and the input menu (#16)

Every TIS call runs in a fresh child process (`name7 --input-source status|register|enable|select [id]|disable`), because a process that was running when the source got registered keeps a frozen view. The writing commands (`enable`, `select`, `disable`) wait for the matching TIS distributed notification (at most 2 s) before they exit, so the change outlives the process.

Verified cause: macOS 26 lists a user-level input method (`~/Library/Input Methods`) in the menu-bar input menu only after the user adds it in System Settings. `TISRegisterInputSource`, `TISEnableInputSource` and `TISSelectInputSource` return `noErr`, TIS then reports the source as enabled and even current, and System Settings lists it under input sources, yet the input menu leaves it out and the selection falls back to another source. Other projects report the same: on macOS 26 enabling from code only leads to the Keyboard pane and the user has to add the source ([Keyman #16704](https://github.com/keymanapp/keyman/issues/16704)); the Allow sheet is drawn from a system-wide cache that only a root registration in `/Library/Input Methods` updates, so a user-level install gets no prompt although `TISEnableInputSource` succeeds ([obadh-macos](https://github.com/unmukto-org/obadh-macos)); see also the [TIS enable/disable notes](https://github.com/themrsung/keyboard-troubleshooting/blob/main/macos-input-method/tis-enable-disable/README.md). Verified fix on macOS 26.6 (computer use plus the user's click): 입력 소스 편집…, select name7 and remove it with −, then + > 한국어 > name7 > 추가; the input menu then lists ABC, name7, 두벌식 and name7 can be selected.

No permission-free signal tells the two states apart. Snapshots on macOS 26.6, read without any permission:

| Signal | Not in the input menu (after the installer enabled it) | Listed and selected (after the user added it) |
|---|---|---|
| TIS enabled: mode, method | true, true | true, true |
| TIS `IsEnableCapable` / `IsSelectCapable` (mode) | 1 / 1 | 1 / 1 |
| TIS current keyboard input source | `io.github.sleepycroc.inputmethod.name7.korean` | `io.github.sleepycroc.inputmethod.name7.korean` |
| TIS enabled-source count for our bundle | 2 | 2 |
| `com.apple.HIToolbox` `AppleEnabledInputSources` has name7 | no | no |
| `com.apple.HIToolbox` `AppleSelectedInputSources` has name7 | yes | yes |
| `com.apple.HIToolbox` `AppleInputSourceHistory` has name7 | yes | yes |
| `com.apple.inputsources` `AppleEnabledThirdPartyInputSources` | name7 mode and method | name7 mode and method |
| Private TIS `IsInvisible` / `IsFromSystem` | - | 0 / 0 |

Adding name7 in System Settings rewrote only `com.apple.inputsources.plist` among the user preferences, with the same two entries; there is no ByHost copy. The only reliable reader is the input menu itself (the TextInputMenuAgent accessibility tree), which needs the Accessibility permission, and v1 requires no permission for installing or switching. So the installer claims only what TIS confirms: the bundle file, registration and enabled state (`InstallPlan.unconfirmedStep` names the first one missing). It no longer selects name7 and never says whether the input menu lists it. After 설치 the view always shows the steps above, worded "입력 메뉴에 name7이 보이지 않으면", ending with picking name7 in the input menu. 제거, when name7 is the current source, selects the source that was current at install time, or 두벌식, ABC or any other selectable source when that one is gone (`InstallPlan.sourceToRestore`); it then disables and deletes name7 even if that selection fails.

Experiments on macOS 26.6 (ad-hoc signed Debug build, menu read through the TextInputMenuAgent AX tree and checked against a screenshot):

| Experiment | TIS (fresh process) | name7 in `HIToolbox` `AppleEnabledInputSources` | Input menu | Approval sheet |
|---|---|---|---|---|
| Installer as before: register, enable, select each in a CLI child | enabled, selected | no | ABC, 두벌식 (checked) | none |
| Register, enable, select in one LaunchServices-launched GUI process, alive 2 s | enabled, selected | no | unchanged | none (source was already enabled) |
| Disable then enable in one GUI process | enabled | no | unchanged | yes, names the calling app |
| Disable then enable in one LaunchServices-launched CLI process | enabled | no | unchanged | yes |
| `TextInputMenuAgent` restarted (SIGTERM, launchd relaunches it) | enabled | no | unchanged | - |
| Select flip-flop (select ours, then the previous source) from a GUI process | select returns 0, current unchanged | no | unchanged | - |
| Disable from a short-lived CLI child | disabled right after, enabled again later | no | unchanged | pending sheet withdrawn |
| An earlier revision of this PR, 설치 pressed three times (the register/enable skipping is unchanged since) | enabled, one source each (no duplicates) | no | unchanged | none for name7; that revision reported the menu state as a missing step, the current view shows 설치됨 / 등록됨 / 켜짐 with 설치했습니다 or 이미 설치되어 있습니다 and the add guide |
| Disable then enable the method only, then the mode and method, from an app that had a sheet before | enabled | no | unchanged | none |
| User removes name7 (−) and adds it again (+ > 한국어 > name7 > 추가) in 입력 소스 편집… | enabled, current | no (only `com.apple.inputsources.plist` was rewritten, same two entries) | ABC, name7, 두벌식; name7 selectable | - |

No signing identity is installed on the test Mac, so a signed build was not compared.

## Caps Lock strategy (D, chosen in #6, tap edge fixed in #20)

A Caps Lock key `flagsChanged` event (keyCode 57) is one `.capsLockTap` only when it is the press edge: `CapsLockEdge` (Name7Core) classifies it by `CGEventSource.keyState(.hidSystemState, key: 57)` at handling time (no permission prompt). That value follows the Caps Lock lock state rather than the physical key (#31: it reads false 2-15 ms after a lock reset while the key is still held), so in practice an event is a press when the lock it turned on has not been reset yet. After every keyCode-57 event the IME turns the system lock off with `IOHIDSetModifierLockState` (IOHIDSystem parameter connection, no permission prompt). The lock also gets turned off when the IME activates and whenever another `flagsChanged` event shows it on. macOS reports lock changes made through IOKit as `flagsChanged` with keyCode 255, so the reset never counts as a tap. Other `flagsChanged` events (Shift and the other modifiers) pass through untouched and never reach the engine.

Why the press edge (#20): on macOS 26.6 a physical tap often arrives as two keyCode-57 events 90-110 ms apart, `lock=true` on the press and `lock=false` around the release (user's log: 04:59:19.094 / 19.180, 30.477 / 30.579, 31.261 / 31.372, 31.992 / 32.098); other taps arrive as one event. Counting every event, as #6 did, toggled twice on those taps and left the mode unchanged. The lock flag cannot tell the edges apart, because a fast press that lands before the previous reset reports `lock=false` too, so the key state read at handling time decides; because it follows the lock, nothing else may turn the lock off between a press and the IME handling it (#31). The `capslock` log line records the event timestamp `t=`, the HID flagsChanged counter `hid=`, `lock=`, `down=`, and `tap`/`duplicate`/`ignored` for every keyCode-57 event.

Why copies are dropped (#24): VS Code hands the IME a second copy of every Caps Lock press, 12-30 ms later with its own timestamp, through the same controller and client, so each press toggled twice. Neither the event's identity nor its input context tells the copy apart, and a time window would drop real taps measured 31 ms apart. `CGEventSource.counterForEventType(.hidSystemState, eventType: .flagsChanged)` (no permission) moves only on a real HID-level modifier change, not on an app's re-dispatch, so `CapsLockPressFilter` (Name7Core, owned by `InputRuntime`) drops a press edge that reads the same counter as the last counted tap. Every keyCode-255 lock reset also logs the counter (`lock reset ... hid=`), which shows whether the IME's own reset moves it.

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

### Fields that bypass the IME (password fields)

macOS bypasses every input method while secure event input is on (Safari password fields and the like), so a Caps Lock tap there never reaches the IME and acts as the macOS Caps Lock lock. name7 leaves those fields to the macOS default; when the IME activates again it turns the lock off (`InputRuntime.activate`), so ordinary fields never inherit it.

#27 added a lock watcher that turned the lock off every 50 ms to keep password fields lowercase. #31 removed it: because the press edge is read from a key state that follows the lock, the watcher firing between a press and the IME handling it made the press read as a release. The IME log of daily use showed 44 dropped presses in builds with the watcher (40 of them within 60 ms after `watcher released system lock`) and none in ~120 taps on builds without it; the remaining `lock=true down=false ignored` lines there are VS Code's copies 2-15 ms after a counted tap. Password fields following the macOS default is the user's decision.

## Long-press uppercase lock (F, chosen in #8)

The item "길게 눌러 대문자 고정" in name7's menu bar menu (`LongPressMonitor`, off by default, stored as `longPressUppercaseLock` in the IME's defaults) turns the feature on. While it is off, no IOHID access call runs, so the Input Monitoring prompt never appears. Turning it on calls `IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)`. While it is on and access is granted, an `IOHIDManager` on the main run loop receives only the keyboard Caps Lock usage, and `CapsPressClassifier` turns each press/release pair into `.tap` or `.longPress` using the HID timestamps.

- Threshold: 0.5 s (Gureum's value). Since #38 the long press is decided the moment the hold reaches it, while the key is still down: the HID press starts a main-queue timer, and when it fires `CapsPressClassifier.reachedThreshold(ofPressAt:)` turns the still-open press into a long press, so the switch and its popup come then; that press's release is ignored. A release before the timer ends a tap (a release found at or past the threshold, when the timer ran late, still counts as a long press). The press logs `hid press`, the timer `hid hold reached the threshold`.
- The tap itself still happens at the press edge, so typing after the press is never late. While the monitor sees the key down (`InputRuntime.capsLockHeld`), the indicator holds back the tap's display (menu bar item and popup) until the release; a long press replaces it. So a press that becomes a long press never shows the language it undoes: English with the lock on goes straight to "대문자 고정 끔" and `A` (#38).
- A `.longPress` hops to the main queue and calls `InputRuntime.shared.send(.capsLockLongPress)`. The same physical press already produced exactly one `.capsLockTap` on its press edge (`CapsLockEdge`, #20; copies from apps like VS Code are dropped by `CapsLockPressFilter`, #24), and `SharedInputState` undoes that tap's mode toggle; then a press that began in Korean ends in English with `uppercaseLock` on, and one that began in English toggles `uppercaseLock` and stays English (#28). Every `.capsLockTap` turns `uppercaseLock` off (switching the language clears the lock, #28) and remembers the lock it had, so the long press first restores that lock with the mode; an English long press therefore still toggles the lock the user saw before the press. The release-edge keyCode-57 event is ignored by the controller, so it neither toggles the mode nor ends the pending press. Any key or commit between the tap and the release ends the press, so the long press then only toggles `uppercaseLock`. The HID path never toggles the mode itself, so it cannot double-toggle with the tap.
- A repeated press restarts the open press, and a release without a press is ignored, so duplicate reports from one keyboard never produce an extra long press.
- The item targets `LongPressMonitor` itself (`toggleOption(_:)`); it moved from the input menu to name7's menu bar menu in #36.
- Missing access (#28): every rebuild changes the ad-hoc signature, and macOS then drops the Input Monitoring grant while the option stays on. With the option on, `IOHIDCheckAccess` runs at launch, when the item is chosen, and on every `NSWorkspace.didActivateApplicationNotification` (the user coming back from System Settings to the app they type in). When access is missing, the manager is stopped and the item reads "길게 눌러 대문자 고정 (입력 모니터링 허용 필요)"; choosing it opens `x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent` and keeps the option on. When the next check sees the grant, the manager starts without the option being toggled.
