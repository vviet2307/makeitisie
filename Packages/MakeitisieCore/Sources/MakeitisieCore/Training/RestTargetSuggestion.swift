import Foundation

/// "You usually rest 3:20 on Squat. Set target to 3:15?"
///
/// Learned from the rests the user actually takes between sets of one
/// exercise. Only ever a suggestion: the user accepts or dismisses it, the
/// target never changes silently, and the suggested value always lies inside
/// the exercise's rest range.
public struct RestTargetSuggestion: Equatable, Sendable {
    /// Sessions of the exercise needed before suggesting anything.
    public static let minimumSessions = 3
    /// Only the most recent sessions count, so old habits fade out.
    public static let sessionWindow = 5
    /// Smaller differences are noise, not a habit.
    public static let minimumDifferenceSeconds = 15
    /// Suggested targets are rounded to this, matching the ±15 s buttons.
    public static let stepSeconds = 15
    /// Share of the sessions considered that must each sit at least
    /// `minimumDifferenceSeconds` from the target, on the same side.
    public static let consistencyShare = 0.75

    public var exerciseName: String
    public var currentTarget: Int
    /// Median of the per-session median rests, in whole seconds.
    public var typicalRestSeconds: Int
    public var suggestedTarget: Int

    public init(exerciseName: String, currentTarget: Int, typicalRestSeconds: Int, suggestedTarget: Int) {
        self.exerciseName = exerciseName
        self.currentTarget = currentTarget
        self.typicalRestSeconds = typicalRestSeconds
        self.suggestedTarget = suggestedTarget
    }

    /// - Parameters:
    ///   - range: The exercise's current rest range (the program slot's).
    ///   - sessions: Rests taken between the user's sets of this exercise,
    ///     one array per session, newest session first.
    /// - Returns: `nil` without enough evidence, when the rests are not
    ///   consistently off target, or when the rounded value is the target.
    public static func make(exerciseName: String, range: RestRange, sessions: [[TimeInterval]]) -> RestTargetSuggestion? {
        guard range.isValid else { return nil }
        let recent = sessions
            .map { $0.filter { $0.isFinite && $0 > 0 } }
            .filter { !$0.isEmpty }
            .prefix(sessionWindow)
        guard recent.count >= minimumSessions else { return nil }

        let sessionMedians = recent.map(median)
        let typical = median(sessionMedians)
        let target = Double(range.target)
        let difference = typical - target
        let threshold = Double(minimumDifferenceSeconds)
        guard abs(difference) >= threshold else { return nil }

        let direction: Double = difference > 0 ? 1 : -1
        let consistent = sessionMedians.filter { ($0 - target) * direction >= threshold }.count
        let needed = Int((Double(sessionMedians.count) * consistencyShare).rounded(.up))
        guard consistent >= needed else { return nil }

        let step = Double(stepSeconds)
        let rounded = Int((typical / step).rounded() * step)
        let suggested = Swift.min(Swift.max(rounded, range.min), range.max)
        guard suggested != range.target else { return nil }

        return RestTargetSuggestion(
            exerciseName: exerciseName,
            currentTarget: range.target,
            typicalRestSeconds: Int(typical.rounded()),
            suggestedTarget: suggested
        )
    }

    /// "You usually rest 3:20 on Squat. Set target to 3:15?"
    public var message: String {
        "You usually rest \(DurationFormatting.clock(typicalRestSeconds)) on \(exerciseName). "
            + "Set target to \(DurationFormatting.clock(suggestedTarget))?"
    }

    /// "Set 3:15"
    public var acceptTitle: String {
        "Set \(DurationFormatting.clock(suggestedTarget))"
    }

    /// The target this suggestion would change `range` to, keeping its bounds.
    public func applied(to range: RestRange) -> RestRange {
        RestRange(min: range.min, target: Swift.min(Swift.max(suggestedTarget, range.min), range.max), max: range.max)
    }

    /// Whether the user already dismissed this exact suggestion. A different
    /// suggested value, or a target changed since, asks again.
    public func isSilenced(by dismissal: RestSuggestionDismissal?) -> Bool {
        guard let dismissal else { return false }
        return dismissal.currentTarget == currentTarget && dismissal.suggestedTarget == suggestedTarget
    }

    /// What to remember when the user dismisses this suggestion.
    public var dismissal: RestSuggestionDismissal {
        RestSuggestionDismissal(currentTarget: currentTarget, suggestedTarget: suggestedTarget)
    }

    /// One session's rests between sets of an exercise: every measured rest
    /// except the one before the exercise's first set, which includes moving
    /// stations and setting up.
    ///
    /// - Parameter sets: The user's completed working sets of the exercise in
    ///   one session, in any order.
    public static func restsBetweenSets(_ sets: [(completedAt: Date, restBefore: TimeInterval?)]) -> [TimeInterval] {
        sets
            .sorted { $0.completedAt < $1.completedAt }
            .dropFirst()
            .compactMap { $0.restBefore }
    }

    static func median(_ values: [TimeInterval]) -> TimeInterval {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}

/// A dismissed rest-target suggestion, remembered per exercise.
public struct RestSuggestionDismissal: Codable, Equatable, Sendable {
    public var currentTarget: Int
    public var suggestedTarget: Int

    public init(currentTarget: Int, suggestedTarget: Int) {
        self.currentTarget = currentTarget
        self.suggestedTarget = suggestedTarget
    }
}
