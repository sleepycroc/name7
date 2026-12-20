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
  - E (pure part): `public enum PopupPlacement { static func frame(size:, caret:, visibleFrame:) -> CGRect; static func centered(size:, in:) -> CGRect }` and `public struct PopupLayout { init(fitting:shape:) }` (panel size and corner radius, #45).
  - F (pure part): `public struct CapsPressClassifier` - feeds press/release timestamps, returns `.tap` / `.longPress` given a threshold, and `reachedThreshold(ofPressAt:)` decides a long press while the key is still down.
  - G (pure part): `public struct InstallPlan` - given `{ registered: Bool, enabled: Bool, selected: Bool, bundleInstalled: Bool, bundleVersionMatches: Bool }` returns the ordered steps to run (copy, register, enable, select) so each step runs only when needed.
- IME process (A creates the files, D fills them):
  - `Name7InputMethod/main.swift` starts `IMKServer` and `NSApplication` with `AppDelegate`.
  - `Name7InputMethod/AppDelegate.swift` - created by A with an empty `applicationDidFinishLaunching`; D adds `InputRuntime.shared` start-up; E adds exactly one line `IndicatorController.start(runtime: .shared)`; F adds exactly one line `LongPressMonitor.start(runtime: .shared)`.
  - `InputRuntime` (D, `Name7InputMethod/InputRuntime.swift`, `@MainActor`, `static let shared`): the single per-process owner of `state: SharedInputState`, `weak var activeController: Name7InputController?`, `func caretRect() -> NSRect?` (via the active client's `attributes(forCharacterIndex:lineHeightRectangle:)`), `func send(_ event: EngineEvent)` (routes to the active controller's engine and applies its output; with no active controller it applies the state-only effect, e.g. `.capsLockLongPress` still toggles `uppercaseLock` via `state`), and `let menu: NSMenu`, the menu of name7's menu bar item. E owns that item, fills the menu's language part and sends `.selectMode`; F sends `.capsLockLongPress` and appends its item to `menu`.
- Installer (G) is independent of the engine: it only copies/registers the IME bundle built by A, with its decision logic in `InstallPlan`.

## Language in name7's menu bar item (#36)

The languages live inside the one input mode: `InputMode` (Name7Core) is their list, and Caps Lock only changes the engine state, never the macOS input source. name7's menu bar item (`IndicatorController`, an `NSStatusItem`) shows the current language as `한` / `A` / `A⇪` and carries name7's menu (`InputRuntime.menu`): one item per `InputMode` with a checkmark on the current one, then the options features add (the long-press uppercase lock). Picking a language sends `.selectMode`, which commits the composition and switches the shared state (reason `.menuPick`); picking the current one changes nothing. The item is visible only while name7 is the selected input source: `InputRuntime` reads the current source at start, on every activation and on every `kTISNotifySelectedKeyboardInputSourceChanged` distributed notification (`isSelected`), and tells the item through `selectionChanged`; the same reading maps the Caps Lock key and takes the mapping off again (see the Caps Lock key). The input menu itself lists name7 once and carries no name7 commands (the controller offers no `menu()`). Adding a language means a new case, its menu title and its branch in `KeyEngine`; nothing changes for macOS or the installer.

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

### Restoring Caps Lock (#46)

The 설치 pane's "Caps Lock 원래대로 되돌리기" runs the embedded input method executable (`Name7InputMethod.app/Contents/MacOS/Name7InputMethod --restore-caps-lock`, `InputMethodIdentity.restoreCapsLockArgument`) as a child process, like the TIS commands. The IME's `main.swift` checks that first argument before it starts `IMKServer`: it calls `SystemCapsLock.unmapCapsLockKey()` and `set(on: false)`, logs one `capslock` line and exits 0, with no IMK server, no UI and no defaults writes. So the app removes exactly the entry the IME adds (the user's own entries stay) with the same code and no permission. It is for a Caps Lock key left mapped to F18 after name7 ended abnormally; pressed while name7 is selected, the running IME maps the key again on its next activation or source change.

The system option "Caps Lock 키로 ABC 입력 소스 전환" (`TISRomanSwitchState`, missing means on) is shown as a gray recommendation to turn it off, with "키보드 설정 열기", only while it is on. Since the user decision of 2026-12-11 (v1 spec, Caps Lock section) it is a recommendation, not the earlier orange warning: left on, it only sometimes overlaps with name7.

## Caps Lock key (D, mapped to F18 in #42)

While name7 is the selected input source, every keyboard service carries one `UserKeyMapping` entry that turns the Caps Lock key (HID usage `0x700000039`) into F18 (`0x70000006D`): `SystemCapsLock.mapCapsLockKey()` adds it with `IOHIDServiceClientSetProperty` (public IOKit, no permission prompt) after reading the keyboard's current list, and `CapsLockKeyMapping` (Name7Core) keeps the user's own entries and leaves a keyboard alone when the user already maps Caps Lock. `InputRuntime` maps on start, on every activation and on every `kTISNotifySelectedKeyboardInputSourceChanged` that finds name7 selected, and removes only its entry (`unmapCapsLockKey()`) when another source is selected or the IME quits (`AppDelegate.applicationWillTerminate` -> `InputRuntime.stop()`). A reboot drops the mapping too, and the next activation adds it back. Every map and unmap reads the keyboards through an `IOHIDEventSystemClient` made for that call (#50): a client kept from the IME's start could no longer write `UserKeyMapping` after the Mac woke from sleep, so the mapping, gone after the wake, failed to come back on every activation and Caps Lock press (`UserKeyMapping write failed`) until the IME restarted, while a new client wrote it at once.

While name7 is selected the mapped key is also a system hot key (`CapsLockHotKey`, Carbon `RegisterEventHotKey` for `kVK_F18` once per combination of Command, Shift, Option and Control, so the key switches while a modifier is held; no permission; unregistered with the mapping). macOS hands a hot key to its owner before any app sees the key, and it reports the press and the release: the press switches at once (`InputRuntime.capsLockKey` -> `.capsLockTap` through the active controller), and both go to `LongPressMonitor` (`caps key press` / `caps key release` in the `capslock` log). Handling F18 as an input method key event was tried first and failed on the real keyboard: IMK delivered every keyDown but never a keyUp, and a Ghostty-based terminal (cmux) still typed F18's escape sequence although the IME returned true, because it encodes a key itself when the input method produced no text. macOS never toggles the Caps Lock lock for a switch, so the key's light stays off; the lock (and its light) is on exactly while name7 is selected with the uppercase lock on (`InputRuntime.syncSystemCapsLock`, run on every state change, every selection reading and every other `flagsChanged`). The engine still ignores the macOS lock flag (English case is Shift or `uppercaseLock`), so the lock never uppercases twice. A keyCode-57 `flagsChanged` means a keyboard the mapping does not cover yet (connected while name7 is selected): `unmappedCapsLockKeyPressed()` maps it and puts the lock back, and that one press switches nothing.

Why the mapping (#42): before it, name7 learned about a tap only from the lock turning on (keyCode-57 `flagsChanged`, read as the press edge by the lock-following key state, #20/#31; VS Code copies dropped by the HID flagsChanged counter, #24) and turned the lock off right after (`IOHIDSetModifierLockState`). The light then flashed on every tap for 10-36 ms; the macOS Caps Lock delay (about 90 ms on the built-in keyboard) ignored short presses because every tap was an off-to-on press, and a lock reset that landed after the release left the keyboard's own Caps Lock state on so the next press turned the lock on with no event at all (#40 worked around both with `CapsLockDelayOverride` and `HIDCapsLockState`). The 2026-12-09 probe that ruled the mapping unnecessary never reset the lock, so only every other tap paid the delay there. With F18 none of that machinery is needed (`CapsLockEdge`, `CapsLockPressFilter` and the #40 overrides are gone), and the long press no longer needs Input Monitoring.

### Fields that bypass the IME (password fields)

macOS bypasses every input method while secure event input is on (Safari password fields and the like), so the mapped Caps Lock key reaches no IME there and switches nothing. The lock follows the uppercase lock, so with `A⇪` on those fields type uppercase too, and otherwise they type as macOS does. When name7 is not the selected source, the Caps Lock key is the macOS Caps Lock again.

## Long-press uppercase lock (F, chosen in #8)

The item "길게 눌러 대문자 고정" in name7's menu bar menu (`LongPressMonitor`, off by default, stored as `longPressUppercaseLock` in the IME's defaults) turns the feature on. Since #42 it needs no permission: the Caps Lock hot key hands every press and release to `LongPressMonitor.capsLockKey(pressed:at:)` with the event times, and `CapsPressClassifier` turns each press/release pair into `.tap` or `.longPress`.

- Threshold: 0.5 s by default (Gureum's value), set between 0.3 and 1.0 s in the app's 일반 pane (see Settings). Since #38 the long press is decided the moment the hold reaches it, while the key is still down: the press starts a main-queue timer, and when it fires `CapsPressClassifier.reachedThreshold(ofPressAt:)` turns the still-open press into a long press, so the switch and its popup come then; that press's release is ignored. A release before the timer ends a tap (a release found at or past the threshold, when the timer ran late, still counts as a long press). The timer logs `caps key hold reached the threshold`.
- The tap itself still happens at the press, so typing after the press is never late. While the option sees the key down (`InputRuntime.capsLockHeld`), the indicator holds back the tap's display (menu bar item and popup) until the release; a long press replaces it. So a press that becomes a long press never shows the language it undoes: English with the lock on goes straight to "대문자 고정 끔" and `A` (#38).
- A `.longPress` calls `InputRuntime.shared.send(.capsLockLongPress)`. The same press already produced exactly one `.capsLockTap`, and `SharedInputState` undoes that tap's mode toggle; then a press that began in Korean ends in English with `uppercaseLock` on, and one that began in English toggles `uppercaseLock` and stays English (#28). Every `.capsLockTap` turns `uppercaseLock` off (switching the language clears the lock, #28) and remembers the lock it had, so the long press first restores that lock with the mode; an English long press therefore still toggles the lock the user saw before the press. Any key or commit between the tap and the release ends the press, so the long press then only toggles `uppercaseLock`.
- A repeated press restarts the open press, and a release without a press is ignored, so key repeats and duplicate reports never produce an extra long press.
- The item targets `LongPressMonitor` itself (`toggleOption(_:)`); it moved from the input menu to name7's menu bar item in #36. Turning it off drops an open press.

## Settings (#44)

The settings live in the IME's defaults domain (`io.github.sleepycroc.inputmethod.name7`, `SettingsDomain.suiteName`), next to `lastInputMode`. `Settings` and `SettingsStore` (Name7Core) define them, so the app and the IME read the same keys, defaults and corrections; every default is the behavior before settings existed.

| Key | Value | Default |
|---|---|---|
| `longPressUppercaseLock` | Bool | false |
| `longPressThreshold` | seconds, clamped to 0.3...1.0; missing or non-finite reads as the default | 0.5 |
| `languageLabel` | `hanA` (`한`/`A`), `gaA` (`가`/`A`), `koEn` (`KO`/`EN`); English gains `⇪` with the uppercase lock; an unknown value reads as the default | `hanA` |
| `popup.*` | the switch popup's style, see Switch popup (#45) | the popup before settings |
| `settingsAppPath` | the app's own path, written at every launch | - |
| `capsLockKeyboardsSkipped` | keyboards whose Caps Lock name7 did not map (the user's own mapping or an unreadable list), written by the IME after every mapping | 0 |

`SettingsStore.reset()` (모든 설정 초기화) removes the first three keys and every `popup.*` key (`SettingsStore.settingsKeys`); the last language, the app path and the Caps Lock status stay.

Sync: whoever writes (the app on every edit, the IME when its menu toggles the long press or the skipped count changes) calls `CFPreferencesAppSynchronize` on the domain and then posts the distributed notification `io.github.sleepycroc.name7.settingsChanged` with `deliverImmediately`. Readers synchronize before they load, so cfprefsd's cache never hands back an old value. The IME has one observer (`InputRuntime`), which reloads and, when the values changed, tells its handlers: the indicator re-titles the menu bar item with the new label, and `LongPressMonitor` updates its checkmark and builds a new `CapsPressClassifier` when the threshold changes or the option is off (dropping an open press). The poster receives its own notification too; reloading equal values does nothing, and no handler posts.

App: the window "name7" is a `NavigationSplitView` with the panes 일반 (`GeneralSettingsView`: long press and threshold, menu bar label, the Caps Lock notice shown while `capsLockKeyboardsSkipped > 0`, reset with a confirmation), 전환 팝업 (`PopupSettingsView`, see Switch popup) and 설치 (the installer view); it opens on 설치 while `~/Library/Input Methods/Name7InputMethod.app` is missing. `SettingsModel` opens the domain with `UserDefaults(suiteName:)` (neither target is sandboxed) and reloads on the notification.

"설정…", the last item of name7's menu after a separator, opens `settingsAppPath` when that path exists, else the app LaunchServices finds for `io.github.sleepycroc.name7`, and activates it. The path comes first because several Debug builds share the bundle id.

## Switch popup (#45)

The popup on every switch (`ModePopup` in `IndicatorController.swift`) draws from `Settings.popup` (`PopupStyle`, Name7Core). The keys are prefixed `popup.`; every default is the popup before settings existed.

| Key | Value | Default |
|---|---|---|
| `popup.enabled` | Bool; off shows no popup on switches | true |
| `popup.preset` | `standard` (HUD material, label color), `light` (white, black text), `dark` (#262626, white text), `accent` (system accent color, white text) | `standard` |
| `popup.backgroundColor`, `popup.textColor` | `#RRGGBB` (stored in upper case); anything else reads as nil, which uses the preset's color | nil |
| `popup.opacity` | the background's opacity, clamped to 0.3...1.0; the text stays opaque | 1.0 |
| `popup.shape` | `roundedRect` (radius 6), `pill`, `circle` | `roundedRect` |
| `popup.size` | `small` 12 pt, `medium` 15 pt, `large` 20 pt (semibold system font) | `medium` |
| `popup.position` | `caret` (the mouse when the caret is unknown), `screenCenter`, `mouse` | `caret` |
| `popup.duration` | seconds shown before the 0.2 s fade, clamped to 0.3...2.0 | 0.7 |
| `popup.koreanText`, `popup.englishText` | the text a switch to that language shows instead of the menu bar label; trimmed, cut to 4 characters, empty reads as nil; English gains `⇪` with the uppercase lock | nil |

Unknown raw values and non-finite numbers read as the defaults, as for the other settings.

- Look: `PopupStyle.fill` is `.material` only for `standard` without a custom background; a custom background is always a solid color, and picking a preset in the app drops both custom colors, so 기본 brings the material back. The panel's content view (layer-backed, clipping to the corner radius) holds an `NSVisualEffectView` (`.hudWindow`) and a solid layer view, one of them hidden, with the label as their sibling on top, so the opacity (the background view's `alphaValue`) never fades the text.
- Size: `PopupLayout(fitting:shape:)` takes the label's fitting size. A rounded rectangle is the old popup (text + 16 wide, at least 30; text + 10 high; radius 6). A pill has radius height/2 and is at least as wide as high. A circle has diameter max(text width + 16, text height + 10) while the text is at most 1.2 times its line height wide; wider text (such as "대문자 고정 켬") gets the pill of the same height.
- Place: `caret` uses `PopupPlacement.frame` at the caret (or a zero-size rect at the mouse), `mouse` always at the mouse, `screenCenter` uses `PopupPlacement.centered(size:in:)` in the visible frame of the screen with the caret (or the mouse).
- Text: a tap or a menu pick shows the language's own text, else the menu bar label; a long press keeps "대문자 고정 켬/끔". The tap held back while the long-press option sees the key down (#38) is unchanged.
- Preview: the app's "실제로 띄워 보기" posts the distributed notification `io.github.sleepycroc.name7.previewPopup` (`SettingsDomain.previewPopupNotification`); `IndicatorController` shows the Korean text once with the current style. The app has the focus then, so the caret position falls back to the mouse. Edits reach the IME through the settings-changed notification before any later press of the button.
- App: `PopupSettingsView` (전환 팝업, between 일반 and 설치) edits every field through `SettingsModel.update` and draws a live preview of the Korean, English and long-press texts, measured with the same `NSTextField` label and `PopupLayout` as the IME, with an `NSVisualEffectView` (`NSViewRepresentable`) for the material.
