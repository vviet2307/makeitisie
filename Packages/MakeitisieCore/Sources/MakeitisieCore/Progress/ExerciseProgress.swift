import Foundation

/// One exercise's history turned into chart points, rest statistics and
/// personal-record badges. The user's working sets only.
public struct ExerciseProgress: Equatable, Sendable {
    /// One logged set, as history stores it.
    public struct SetRecord: Equatable, Sendable {
        public var weightKg: Double
        public var reps: Int
        public var rir: Int?
        public var restBefore: TimeInterval?
        public var restStatus: RestStatus?

        public init(weightKg: Double, reps: Int, rir: Int? = nil, restBefore: TimeInterval? = nil, restStatus: RestStatus? = nil) {
            self.weightKg = weightKg
            self.reps = reps
            self.rir = rir
            self.restBefore = restBefore
            self.restStatus = restStatus
        }

        var performed: PerformedSet {
            PerformedSet(weightKg: weightKg, reps: reps, rir: rir)
        }
    }

    /// One finished workout with the exercise; sets in the order done.
    public struct SessionRecord: Equatable, Sendable {
        public var date: Date
        public var sets: [SetRecord]

        public init(date: Date, sets: [SetRecord]) {
            self.date = date
            self.sets = sets
        }
    }

    /// A value on a given day, for charts.
    public struct Point: Equatable, Sendable, Identifiable {
        public var date: Date
        public var value: Double

        public init(date: Date, value: Double) {
            self.date = date
            self.value = value
        }

        public var id: Date { date }
    }

    /// One workout, for the history list.
    public struct Session: Equatable, Sendable, Identifiable {
        public var date: Date
        public var sets: [PerformedSet]
        /// Highest estimated 1RM (Epley); `nil` when nothing was loaded.
        public var bestEstimateKg: Double?
        /// The heaviest set (ties: more reps).
        public var topSet: PerformedSet?
        public var volumeKg: Double
        public var totalReps: Int
        /// Records set in this workout against everything before it.
        public var records: [PersonalRecord.Kind]

        public var id: Date { date }
    }

    public var exerciseName: String
    /// Newest first, for the history list.
    public var sessions: [Session]
    /// Oldest first, for charts. Workouts without a loaded set have no
    /// e1RM or top-set point.
    public var estimatedOneRepMax: [Point]
    public var topSetWeight: [Point]
    public var volume: [Point]
    public var totalReps: [Point]
    /// Mean of the measured rests between sets (the rest before each
    /// workout's first set includes moving stations, so it is left out).
    public var averageRest: TimeInterval?
    /// Share of those rests inside the exercise's range at the time.
    public var restedInRange: WorkoutSummary.RestShare?

    /// Bodyweight-only history: charts show reps instead of load.
    public var isUnloaded: Bool { estimatedOneRepMax.isEmpty }

    /// The best estimate ever, with the day it was set.
    public var bestEstimate: Point? {
        estimatedOneRepMax.max { $0.value < $1.value }
    }

    /// - Parameter sessions: Finished workouts in any order.
    public static func make(exerciseName: String, sessions records: [SessionRecord]) -> ExerciseProgress {
        let chronological = records
            .map { SessionRecord(date: $0.date, sets: $0.sets.filter(isUsable)) }
            .filter { !$0.sets.isEmpty }
            .sorted { $0.date < $1.date }

        var history: [PerformedSet] = []
        var sessions: [Session] = []
        for record in chronological {
            let performed = record.sets.map(\.performed)
            let records = PersonalRecords.detect(exerciseName: exerciseName, sets: performed, history: history)
            sessions.append(session(on: record.date, sets: performed, records: records.map(\.kind)))
            history += performed
        }

        let betweenSets = chronological.flatMap { $0.sets.dropFirst() }
        let rests = betweenSets.compactMap(\.restBefore).filter { $0.isFinite && $0 > 0 }
        let statuses = betweenSets.compactMap(\.restStatus)

        return ExerciseProgress(
            exerciseName: exerciseName,
            sessions: Array(sessions.reversed()),
            estimatedOneRepMax: sessions.compactMap { session in
                session.bestEstimateKg.map { Point(date: session.date, value: $0) }
            },
            topSetWeight: sessions.compactMap { session -> Point? in
                guard let top = session.topSet, top.weightKg > 0 else { return nil }
                return Point(date: session.date, value: top.weightKg)
            },
            volume: sessions.map { Point(date: $0.date, value: $0.volumeKg) },
            totalReps: sessions.map { Point(date: $0.date, value: Double($0.totalReps)) },
            averageRest: rests.isEmpty ? nil : rests.reduce(0, +) / Double(rests.count),
            restedInRange: WorkoutSummary.restShare(of: statuses)
        )
    }

    private static func isUsable(_ set: SetRecord) -> Bool {
        set.weightKg.isFinite && set.weightKg >= 0 && set.reps >= 0
    }

    private static func session(on date: Date, sets: [PerformedSet], records: [PersonalRecord.Kind]) -> Session {
        Session(
            date: date,
            sets: sets,
            bestEstimateKg: sets.compactMap(\.estimatedOneRepMaxKg).max(),
            topSet: sets.max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) },
            volumeKg: sets.reduce(0) { $0 + WorkoutSummary.volume(of: $1) },
            totalReps: sets.reduce(0) { $0 + Swift.max(0, $1.reps) },
            records: records
        )
    }
}
