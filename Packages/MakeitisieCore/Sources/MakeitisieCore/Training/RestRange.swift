import Foundation

/// Where an actual rest duration landed relative to an exercise's rest range.
public enum RestStatus: String, CaseIterable, Codable, Sendable {
    /// Shorter than the range minimum: expect fewer reps on compounds.
    case under
    /// Inside the range: good to go.
    case inRange
    /// Longer than the range maximum: mostly harmless, but slows the session.
    case over
}

/// An evidence-based rest interval, in whole seconds.
///
/// The timer counts down to `target`; `min` and `max` bound the "good to go"
/// zone used for colour states, warnings and learning suggestions.
public struct RestRange: Codable, Hashable, Sendable {
    public var min: Int
    public var target: Int
    public var max: Int

    public init(min: Int, target: Int, max: Int) {
        self.min = min
        self.target = target
        self.max = max
    }

    public var isValid: Bool {
        min > 0 && min <= target && target <= max
    }

    public func status(forRestSeconds seconds: TimeInterval) -> RestStatus {
        if seconds < TimeInterval(min) { return .under }
        if seconds > TimeInterval(max) { return .over }
        return .inRange
    }

    /// "2:00–4:00"
    public var formatted: String {
        "\(DurationFormatting.clock(min))–\(DurationFormatting.clock(max))"
    }
}
