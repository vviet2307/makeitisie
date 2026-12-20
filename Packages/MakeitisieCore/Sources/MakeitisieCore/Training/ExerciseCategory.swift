import Foundation

/// How an exercise is classified. Drives the default rest range and whether
/// the exercise counts as a compound lift.
public enum ExerciseCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Squat, bench, deadlift, rows, overhead press: 2–4 min rest.
    case heavyCompound
    /// Lunges, pulldowns, machine presses: 90 s–3 min rest.
    case accessoryCompound
    /// Curls, raises, extensions: 60–120 s rest.
    case isolation

    public var id: String { rawValue }

    public var isCompound: Bool { self != .isolation }

    public var displayName: String {
        switch self {
        case .heavyCompound: "Heavy compound"
        case .accessoryCompound: "Accessory compound"
        case .isolation: "Isolation"
        }
    }

    public init(from decoder: any Decoder) throws {
        self = try StrictEnumDecoding.decode(Self.self, from: decoder)
    }
}
