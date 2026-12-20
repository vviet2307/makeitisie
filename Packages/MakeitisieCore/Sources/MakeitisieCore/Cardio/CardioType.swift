import Foundation

/// Cardio session types offered by the cardio picker.
public enum CardioType: String, CaseIterable, Codable, Sendable, Identifiable {
    case inclineWalk
    case outdoorWalk
    case bike
    case stairClimber
    case rower
    case elliptical
    case run
    case intervals
    case other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .inclineWalk: "Incline walk"
        case .outdoorWalk: "Outdoor walk"
        case .bike: "Bike"
        case .stairClimber: "Stair climber"
        case .rower: "Rower"
        case .elliptical: "Elliptical"
        case .run: "Run"
        case .intervals: "Intervals (HIIT)"
        case .other: "Other"
        }
    }

    /// SF Symbol shown on buttons, history rows and the Live Activity.
    public var symbol: String {
        switch self {
        case .inclineWalk: "figure.hiking"
        case .outdoorWalk: "figure.walk"
        case .bike: "figure.indoor.cycle"
        case .stairClimber: "figure.stair.stepper"
        case .rower: "figure.rower"
        case .elliptical: "figure.elliptical"
        case .run: "figure.run"
        case .intervals: "figure.highintensity.intervaltraining"
        case .other: "heart.circle"
        }
    }

    /// Machine settings that make sense for the type.
    public var settings: [CardioSetting] {
        switch self {
        case .inclineWalk, .run: [.speed, .incline]
        case .bike, .stairClimber, .rower, .elliptical: [.level]
        case .outdoorWalk, .intervals, .other: []
        }
    }

    /// Whether a distance is usually known (a display or a route).
    public var tracksDistance: Bool {
        switch self {
        case .inclineWalk, .outdoorWalk, .bike, .rower, .run: true
        case .stairClimber, .elliptical, .intervals, .other: false
        }
    }

    /// Walk or run, for the treadmill equations.
    var gait: CardioEnergy.Gait? {
        switch self {
        case .inclineWalk, .outdoorWalk: .walking
        case .run: .running
        default: nil
        }
    }
}

/// A machine setting recorded with a session.
public enum CardioSetting: String, CaseIterable, Sendable {
    case speed
    case incline
    case level
}

/// Distance follows the weight unit: kilometres with kg, miles with lb.
public enum DistanceUnit: String, CaseIterable, Sendable {
    case km
    case mi

    public static let kilometersPerMile = 1.609344

    public init(weightUnit: WeightUnit) {
        self = weightUnit == .lb ? .mi : .km
    }

    public var symbol: String { rawValue }

    public var speedSymbol: String {
        switch self {
        case .km: "km/h"
        case .mi: "mph"
        }
    }

    public func fromKilometers(_ kilometers: Double) -> Double {
        switch self {
        case .km: kilometers
        case .mi: kilometers / Self.kilometersPerMile
        }
    }

    public func toKilometers(_ value: Double) -> Double {
        switch self {
        case .km: value
        case .mi: value * Self.kilometersPerMile
        }
    }
}
