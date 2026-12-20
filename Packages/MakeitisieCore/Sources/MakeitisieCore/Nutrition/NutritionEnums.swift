import Foundation

/// Used by Mifflin-St Jeor and the minimum-calorie warning.
public enum BiologicalSex: String, CaseIterable, Codable, Sendable, Identifiable {
    case male
    case female

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .male: "Male"
        case .female: "Female"
        }
    }
}

/// Activity multiplier applied to BMR to estimate maintenance calories.
public enum ActivityLevel: String, CaseIterable, Codable, Sendable, Identifiable {
    case sedentary
    case lightlyActive
    case moderatelyActive
    case veryActive
    case extraActive

    public var id: String { rawValue }

    public var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .lightlyActive: 1.375
        case .moderatelyActive: 1.55
        case .veryActive: 1.725
        case .extraActive: 1.9
        }
    }

    public var displayName: String {
        switch self {
        case .sedentary: "Sedentary"
        case .lightlyActive: "Lightly active"
        case .moderatelyActive: "Moderately active"
        case .veryActive: "Very active"
        case .extraActive: "Extra active"
        }
    }
}

/// Share of estimated cardio calories added back to the daily budget.
/// Defaults to `.off` because burn estimates are often 20–40 % off.
public enum CardioKcalAddBack: Double, CaseIterable, Codable, Sendable, Identifiable {
    case off = 0
    case half = 0.5
    case full = 1

    public var id: Double { rawValue }

    public var displayName: String {
        switch self {
        case .off: "0 %"
        case .half: "50 %"
        case .full: "100 %"
        }
    }

    /// The share of `cardioKcal` added to the calorie target, rounded.
    public func addedKcal(of cardioKcal: Int) -> Int {
        Int((Double(Swift.max(0, cardioKcal)) * rawValue).rounded())
    }
}
