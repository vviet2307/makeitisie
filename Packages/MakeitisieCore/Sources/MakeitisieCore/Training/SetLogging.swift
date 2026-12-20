import Foundation

/// Bounds for values entered while logging a workout.
public enum SetLoggingLimits {
    /// 0 is allowed: a failed attempt is still a logged set.
    public static let reps = 0...100
    /// Reps in reserve. 4 means "4 or more".
    public static let rir = 0...4
    public static let setsPerExercise = 1...20
    public static let exercisesPerSession = 1...30
}

/// A completed set reduced to what history and progression need.
public struct PerformedSet: Equatable, Sendable {
    public var weightKg: Double
    public var reps: Int
    public var rir: Int?

    public init(weightKg: Double, reps: Int, rir: Int? = nil) {
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
    }

    /// Estimated one-rep max (Epley); `nil` for bodyweight-only or 0-rep sets.
    public var estimatedOneRepMaxKg: Double? {
        OneRepMax.epley(weightKg: weightKg, reps: reps)
    }
}

/// The weight and target reps a planned set row starts with.
public struct PrefilledSet: Equatable, Sendable {
    public var weightKg: Double
    public var targetReps: Int

    public init(weightKg: Double, targetReps: Int) {
        self.weightKg = weightKg
        self.targetReps = targetReps
    }
}

/// Pre-fills planned set rows from the last time an exercise was performed.
///
/// The rule is "repeat last performance": set *n* starts at last session's
/// set *n* (or its final set when there were fewer), with reps kept inside the
/// rep range. Without history, rows start empty at the bottom of the range.
/// The user's own rows use `ProgressionEngine` when it has a suggestion; this
/// fills Duo partner rows (never progressed) and is the fallback otherwise.
public enum SetPrefill {
    public static func rows(count: Int, repRange: RepRange, lastPerformance: [PerformedSet]) -> [PrefilledSet] {
        guard count > 0 else { return [] }
        return (0..<count).map { index in
            let source = index < lastPerformance.count ? lastPerformance[index] : lastPerformance.last
            guard let source else {
                return PrefilledSet(weightKg: 0, targetReps: repRange.min)
            }
            return PrefilledSet(
                weightKg: Swift.max(0, source.weightKg),
                targetReps: clamp(source.reps, to: repRange)
            )
        }
    }

    private static func clamp(_ reps: Int, to range: RepRange) -> Int {
        Swift.min(Swift.max(reps, range.min), range.max)
    }
}
