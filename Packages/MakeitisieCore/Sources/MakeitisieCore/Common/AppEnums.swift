import Foundation

/// App colour scheme preference. Dark is the default: the app is designed
/// dark-first for gym lighting, with light mode fully supported.
public enum AppearancePreference: String, CaseIterable, Codable, Sendable, Identifiable {
    case dark
    case system
    case light

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: "Dark"
        case .system: "System"
        case .light: "Light"
        }
    }
}

/// Where a body metric came from. Lets HealthKit plug in later without
/// changing the stored records.
public enum DataSourceKind: String, CaseIterable, Codable, Sendable {
    case manual
    case healthKit
}
