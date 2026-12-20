import Foundation

/// Inclusive target rep range for double progression, e.g. 8–12.
public struct RepRange: Codable, Hashable, Sendable {
    public var min: Int
    public var max: Int

    public init(min: Int, max: Int) {
        self.min = min
        self.max = max
    }

    public var isValid: Bool { min >= 1 && max >= min }

    public func contains(_ reps: Int) -> Bool {
        reps >= min && reps <= max
    }

    /// "8–12", or "5" when min == max.
    public var formatted: String {
        min == max ? "\(min)" : "\(min)–\(max)"
    }
}
