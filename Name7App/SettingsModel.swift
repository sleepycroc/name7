import Foundation
import Name7Core
import Observation

/// The app's view of the settings in the input method's defaults domain. Every edit is stored and
/// announced with the settings-changed distributed notification; the view reloads on that notification.
@MainActor
@Observable
final class SettingsModel {
    private(set) var settings = Settings.defaults
    private(set) var capsLockKeyboardsSkipped = 0

    private let store = SettingsStore(defaults: SettingsModel.sharedDefaults())

    init() {
        reload()
    }

    /// Records this build's path so the input method's "설정…" opens it before any other copy.
    static func recordAppPath() {
        SettingsStore(defaults: sharedDefaults()).appPath = Bundle.main.bundleURL.path
        CFPreferencesAppSynchronize(SettingsDomain.suiteName as CFString)
    }

    func reload() {
        CFPreferencesAppSynchronize(SettingsDomain.suiteName as CFString)
        settings = store.load()
        capsLockKeyboardsSkipped = store.capsLockKeyboardsSkipped
    }

    func update(_ edit: (inout Settings) -> Void) {
        var edited = settings
        edit(&edited)
        guard edited != settings else { return }
        settings = edited
        store.save(edited)
        Self.postChanged()
    }

    func reset() {
        store.reset()
        settings = store.load()
        Self.postChanged()
    }

    /// Asks the running input method to show the switch popup once with the stored style.
    func previewPopup() {
        Self.post(SettingsDomain.previewPopupNotification)
    }

    private static func postChanged() {
        CFPreferencesAppSynchronize(SettingsDomain.suiteName as CFString)
        post(SettingsDomain.changedNotification)
    }

    private static func post(_ name: String) {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(name), object: nil, userInfo: nil, deliverImmediately: true
        )
    }

    private static func sharedDefaults() -> UserDefaults {
        guard let defaults = UserDefaults(suiteName: SettingsDomain.suiteName) else {
            preconditionFailure("cannot open the defaults domain \(SettingsDomain.suiteName)")
        }
        return defaults
    }
}
