import Foundation

/// Defaults applied when an exercise does not specify its own rest range or
/// load increment (new exercises, or imported files that omit them).
///
/// `evidenceBased` encodes the rest-interval research summarised in the README
/// (Schoenfeld et al. 2016, Grgic et al. 2017/2018, Singer et al. 2024): longer
/// rest on heavy compounds preserves reps and load, which drive progress.
public struct TrainingDefaults: Equatable, Sendable {
    public var heavyCompoundRest: RestRange
    public var accessoryCompoundRest: RestRange
    public var isolationRest: RestRange
    /// Upper-body and isolation exercises.
    public var upperBodyIncrementKg: Double
    /// Lower-body compound exercises (squat, deadlift, leg press, lunges...).
    public var lowerBodyCompoundIncrementKg: Double

    public init(
        heavyCompoundRest: RestRange,
        accessoryCompoundRest: RestRange,
        isolationRest: RestRange,
        upperBodyIncrementKg: Double,
        lowerBodyCompoundIncrementKg: Double
    ) {
        self.heavyCompoundRest = heavyCompoundRest
        self.accessoryCompoundRest = accessoryCompoundRest
        self.isolationRest = isolationRest
        self.upperBodyIncrementKg = upperBodyIncrementKg
        self.lowerBodyCompoundIncrementKg = lowerBodyCompoundIncrementKg
    }

    public static let evidenceBased = TrainingDefaults(
        heavyCompoundRest: RestRange(min: 120, target: 180, max: 240),
        accessoryCompoundRest: RestRange(min: 90, target: 120, max: 180),
        isolationRest: RestRange(min: 60, target: 90, max: 120),
        upperBodyIncrementKg: 2.5,
        lowerBodyCompoundIncrementKg: 5
    )

    /// Sets for an exercise added without a plan (during a workout or in the
    /// program editor).
    public static let defaultSetCount = 3

    /// Rep range for an exercise added without a plan: heavier categories
    /// train lower in the hypertrophy range.
    public static func repRange(for category: ExerciseCategory) -> RepRange {
        switch category {
        case .heavyCompound: RepRange(min: 6, max: 10)
        case .accessoryCompound: RepRange(min: 8, max: 12)
        case .isolation: RepRange(min: 10, max: 15)
        }
    }

    public func restRange(for category: ExerciseCategory) -> RestRange {
        switch category {
        case .heavyCompound: heavyCompoundRest
        case .accessoryCompound: accessoryCompoundRest
        case .isolation: isolationRest
        }
    }

    public func loadIncrementKg(for category: ExerciseCategory, primaryMuscle: MuscleGroup) -> Double {
        category.isCompound && primaryMuscle.isLowerBody
            ? lowerBodyCompoundIncrementKg
            : upperBodyIncrementKg
    }
}
