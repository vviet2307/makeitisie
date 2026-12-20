import Foundation

/// Primary muscle groups used for program days and exercise classification.
public enum MuscleGroup: String, CaseIterable, Codable, Sendable, Identifiable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case forearms
    case quads
    case hamstrings
    case glutes
    case calves
    case core
    case fullBody

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .chest: "Chest"
        case .back: "Back"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        case .core: "Core"
        case .fullBody: "Full body"
        }
    }

    /// Lower-body compounds progress in bigger load jumps (+5 kg by default).
    public var isLowerBody: Bool {
        switch self {
        case .quads, .hamstrings, .glutes, .calves: true
        default: false
        }
    }

    public init(from decoder: any Decoder) throws {
        self = try StrictEnumDecoding.decode(Self.self, from: decoder)
    }
}

extension Sequence where Element == MuscleGroup {
    /// "Chest / Shoulders / Triceps"
    public var displayList: String {
        map(\.displayName).joined(separator: " / ")
    }

    /// Removes duplicates while keeping the first occurrence order.
    public var uniquedPreservingOrder: [MuscleGroup] {
        var seen = Set<MuscleGroup>()
        return filter { seen.insert($0).inserted }
    }
}
