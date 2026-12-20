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
}
