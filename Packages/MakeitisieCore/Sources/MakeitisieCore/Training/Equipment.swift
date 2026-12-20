import Foundation

/// Equipment an exercise is performed with.
public enum Equipment: String, CaseIterable, Codable, Sendable, Identifiable {
    case barbell
    case dumbbell
    case machine
    case cable
    case smithMachine
    case kettlebell
    case bodyweight
    case band
    case other

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .machine: "Machine"
        case .cable: "Cable"
        case .smithMachine: "Smith machine"
        case .kettlebell: "Kettlebell"
        case .bodyweight: "Bodyweight"
        case .band: "Band"
        case .other: "Other"
        }
    }

    public init(from decoder: any Decoder) throws {
        self = try StrictEnumDecoding.decode(Self.self, from: decoder)
    }
}
