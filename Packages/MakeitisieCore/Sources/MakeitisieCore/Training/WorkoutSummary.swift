import Foundation

/// Totals shown when a workout is finished.
public struct WorkoutSummary: Equatable, Sendable {
    /// One exercise's completed work.
    public struct ExerciseInput: Equatable, Sendable {
        public var name: String
        public var sets: [PerformedSet]
        /// Where each measured rest before these sets landed in the range.
        /// Sets without a measured rest (the first of the workout, after a
        /// break) have no entry.
        public var restStatuses: [RestStatus]

        public init(name: String, sets: [PerformedSet], restStatuses: [RestStatus] = []) {
            self.name = name
            self.sets = sets
            self.restStatuses = restStatuses
        }
    }

    /// "Rested in range: 83 % (10 of 12 sets)"
    public struct RestShare: Equatable, Sendable {
        public var inRange: Int
        /// Sets with a measured rest; always greater than zero.
        public var measured: Int

        public init(inRange: Int, measured: Int) {
            self.inRange = inRange
            self.measured = measured
        }

        /// Whole percent, 0–100.
        public var percent: Int {
            guard measured > 0 else { return 0 }
            return Int((Double(inRange) / Double(measured) * 100).rounded())
        }
    }

    public struct ExerciseLine: Equatable, Sendable {
        public var name: String
        public var completedSets: Int
        public var totalReps: Int
        public var volumeKg: Double
        /// Highest estimated 1RM; for unloaded sets, the most reps.
        public var bestSet: PerformedSet?
    }

    public var duration: TimeInterval
    public var completedSets: Int
    public var totalReps: Int
    /// Σ weight × reps over all sets.
    public var volumeKg: Double
    /// Exercises with at least one completed set, in workout order.
    public var exercises: [ExerciseLine]
    /// Share of sets rested inside their range; `nil` when no rest was
    /// measured.
    public var restedInRange: RestShare?
    /// Duo mode only: how the partner's sets lined up with the user's rest.
    public var duoSync: DuoSyncTally?

    public static func make(
        exercises: [ExerciseInput],
        startedAt: Date,
        endedAt: Date,
        duoSync: DuoSyncTally? = nil
    ) -> WorkoutSummary {
        let lines = exercises
            .filter { !$0.sets.isEmpty }
            .map { input in
                ExerciseLine(
                    name: input.name,
                    completedSets: input.sets.count,
                    totalReps: input.sets.reduce(0) { $0 + $1.reps },
                    volumeKg: input.sets.reduce(0) { $0 + volume(of: $1) },
                    bestSet: bestSet(in: input.sets)
                )
            }
        return WorkoutSummary(
            duration: Swift.max(0, endedAt.timeIntervalSince(startedAt)),
            completedSets: lines.reduce(0) { $0 + $1.completedSets },
            totalReps: lines.reduce(0) { $0 + $1.totalReps },
            volumeKg: lines.reduce(0) { $0 + $1.volumeKg },
            exercises: lines,
            restedInRange: restShare(of: exercises.flatMap(\.restStatuses)),
            duoSync: duoSync
        )
    }

    static func restShare(of statuses: [RestStatus]) -> RestShare? {
        guard !statuses.isEmpty else { return nil }
        return RestShare(inRange: statuses.filter { $0 == .inRange }.count, measured: statuses.count)
    }

    static func volume(of set: PerformedSet) -> Double {
        Swift.max(0, set.weightKg) * Double(Swift.max(0, set.reps))
    }

    /// Loaded sets are ranked by estimated 1RM (ties: heavier weight);
    /// unloaded sets only win when nothing was loaded, by most reps.
    static func bestSet(in sets: [PerformedSet]) -> PerformedSet? {
        let loaded = sets.filter { $0.estimatedOneRepMaxKg != nil }
        if !loaded.isEmpty {
            return loaded.max { lhs, rhs in
                let left = lhs.estimatedOneRepMaxKg ?? 0
                let right = rhs.estimatedOneRepMaxKg ?? 0
                return left == right ? lhs.weightKg < rhs.weightKg : left < right
            }
        }
        return sets.max { $0.reps < $1.reps }
    }
}
