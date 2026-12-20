import Foundation

/// A best-ever result set in a workout.
public struct PersonalRecord: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        /// Heaviest weight ever lifted on the exercise.
        case weight
        /// Most reps ever at this weight or heavier.
        case reps
        /// Highest estimated one-rep max (Epley).
        case estimatedOneRepMax

        public var title: String {
            switch self {
            case .weight: "Heaviest weight"
            case .reps: "Most reps"
            case .estimatedOneRepMax: "Best e1RM"
            }
        }
    }

    public var exerciseName: String
    public var kind: Kind
    /// The set that set the record.
    public var set: PerformedSet

    public init(exerciseName: String, kind: Kind, set: PerformedSet) {
        self.exerciseName = exerciseName
        self.kind = kind
        self.set = set
    }

    /// "Heaviest weight · 100 kg × 3", "Most reps at 80 kg · 9 reps",
    /// "Best e1RM · 106.7 kg (90 kg × 6)".
    public func detail(unit: WeightUnit, locale: Locale = .current) -> String {
        let performed = PerformedSetFormatter.string(for: set, unit: unit, locale: locale)
        switch kind {
        case .weight:
            return "\(kind.title) · \(performed)"
        case .reps:
            guard set.weightKg > 0 else { return "\(kind.title) · \(set.reps) reps" }
            let weight = WeightFormatter.string(fromKilograms: set.weightKg, unit: unit, locale: locale)
            return "\(kind.title) at \(weight) · \(set.reps) reps"
        case .estimatedOneRepMax:
            let estimate = set.estimatedOneRepMaxKg.map { kilograms in
                unit.fromKilograms(kilograms)
                    .formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
                    + " \(unit.symbol)"
            } ?? "–"
            return "\(kind.title) · \(estimate) (\(performed))"
        }
    }
}

/// Finds the personal records in one workout's sets of an exercise.
///
/// Records need something to beat: an exercise's first workout sets the
/// baseline and has none. At most one record of each kind per exercise.
public enum PersonalRecords {
    private static let tolerance = 1e-6

    /// - Parameters:
    ///   - sets: The user's completed working sets of the exercise in this
    ///     workout.
    ///   - history: The user's working sets of the exercise in every earlier
    ///     finished workout.
    public static func detect(exerciseName: String, sets: [PerformedSet], history: [PerformedSet]) -> [PersonalRecord] {
        let today = sets.filter(isUsable)
        let before = history.filter(isUsable)
        guard !today.isEmpty, !before.isEmpty else { return [] }

        return [
            weightRecord(in: today, before: before),
            repRecord(in: today, before: before),
            oneRepMaxRecord(in: today, before: before),
        ]
        .compactMap { found in
            found.map { PersonalRecord(exerciseName: exerciseName, kind: $0.kind, set: $0.set) }
        }
    }

    private static func isUsable(_ set: PerformedSet) -> Bool {
        set.weightKg.isFinite && set.weightKg >= 0 && set.reps > 0
    }

    private static func weightRecord(in today: [PerformedSet], before: [PerformedSet]) -> (kind: PersonalRecord.Kind, set: PerformedSet)? {
        guard let heaviest = today.max(by: { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }),
              heaviest.weightKg > 0 else { return nil }
        let previous = before.map(\.weightKg).max() ?? 0
        guard heaviest.weightKg > previous + tolerance else { return nil }
        return (kind: PersonalRecord.Kind.weight, set: heaviest)
    }

    /// More reps than ever at this weight or heavier. A set heavier than
    /// anything before has nothing to compare with: that is a weight record.
    private static func repRecord(in today: [PerformedSet], before: [PerformedSet]) -> (kind: PersonalRecord.Kind, set: PerformedSet)? {
        let beaten = today.filter { set in
            let comparable = before.filter { $0.weightKg >= set.weightKg - tolerance }
            guard let best = comparable.map(\.reps).max() else { return false }
            return set.reps > best
        }
        return beaten
            .max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }
            .map { (kind: PersonalRecord.Kind.reps, set: $0) }
    }

    private static func oneRepMaxRecord(in today: [PerformedSet], before: [PerformedSet]) -> (kind: PersonalRecord.Kind, set: PerformedSet)? {
        guard let previous = before.compactMap(\.estimatedOneRepMaxKg).max() else { return nil }
        let best = today
            .compactMap { set in set.estimatedOneRepMaxKg.map { (set: set, estimate: $0) } }
            .max { ($0.estimate, $0.set.weightKg) < ($1.estimate, $1.set.weightKg) }
        guard let best, best.estimate > previous + tolerance else { return nil }
        return (kind: PersonalRecord.Kind.estimatedOneRepMax, set: best.set)
    }
}
