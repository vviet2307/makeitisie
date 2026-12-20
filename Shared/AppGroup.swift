import Foundation

/// App Group shared by the app and its widget extension (Live Activities).
///
/// The identifier must match the App Group capability of both targets. If you
/// change the bundle identifier prefix, change it here and in both
/// `.entitlements` files (or in `project.yml` and regenerate).
enum AppGroup {
    static let identifier = "group.com.vviet2307.makeitisie"

    /// `nil` when the App Group entitlement is missing (e.g. signing not set up).
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// Defaults shared with the widget extension; falls back to the app's own
    /// defaults if the suite cannot be created.
    static var userDefaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}
