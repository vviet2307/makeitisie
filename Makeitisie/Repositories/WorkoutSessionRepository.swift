import Foundation
import MakeitisieCore
import SwiftData

/// The user's working sets from the last finished session that included an
/// exercise.
struct LastPerformance: Equatable {
    let date: Date
    let sets: [PerformedSet]
}

/// Reads workout sessions and exercise history.
@MainActor
final class WorkoutSessionRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// The unfinished session, if any. The app allows only one at a time.
    func activeSession() throws -> WorkoutSession? {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate<WorkoutSession> { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Completed, non-warm-up sets the user (not a partner) did in the most
    /// recent finished session containing `exercise`, in set order.
    ///
    /// Walks the exercise's own sets instead of fetching with a predicate:
    /// relationship predicates on optional to-one links are unreliable on
    /// early iOS 17 releases, and one exercise's history is small.
    func lastPerformance(of exercise: Exercise) -> LastPerformance? {
        finishedSessions(in: mySets(of: exercise)).first.map(Self.makeLastPerformance)
    }

    /// The same for a Duo partner, from the sets saved to their profile
    /// (only when they keep a history).
    func lastPerformance(of exercise: Exercise, by partner: Partner) -> LastPerformance? {
        let exerciseID = exercise.persistentModelID
        let theirs = partner.loggedSets.filter {
            $0.performedBy == .partner && $0.exercise?.persistentModelID == exerciseID
        }
        return finishedSessions(in: theirs).first.map(Self.makeLastPerformance)
    }

    /// Rests the user took between sets of `exercise`, one array per
    /// finished session, newest session first. Feeds rest-target
    /// suggestions.
    func restHistory(of exercise: Exercise) -> [[TimeInterval]] {
        finishedSessions(in: mySets(of: exercise)).map { group in
            RestTargetSuggestion.restsBetweenSets(group.sets.compactMap { set in
                set.completedAt.map { (completedAt: $0, restBefore: set.restBefore) }
            })
        }
    }

    /// The user's recent finished workouts with `exercise`, newest first, as
    /// the progression engine reads them.
    func progressionHistory(of exercise: Exercise) -> [ProgressionSession] {
        finishedSessions(in: mySets(of: exercise))
            .prefix(ProgressionEngine.sessionWindow)
            .map { group in
                ProgressionSession(date: group.endedAt, sets: group.sets.map(Self.progressionSet))
            }
    }

    /// Every working set the user did of `exercise` in finished sessions;
    /// personal records are measured against them.
    func performedSets(of exercise: Exercise) -> [PerformedSet] {
        finishedSessions(in: mySets(of: exercise)).flatMap { $0.sets.map(Self.performedSet) }
    }

    /// Best estimated 1RM per finished session for each exercise the user
    /// loaded, newest first, from the most recent `sessionLimit` sessions.
    func strengthSeries(sessionLimit: Int = 60) throws -> [StrengthTrend.Series] {
        var descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate<WorkoutSession> { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = sessionLimit

        var series: [PersistentIdentifier: StrengthTrend.Series] = [:]
        for session in try context.fetch(descriptor) {
            guard let endedAt = session.endedAt else { continue }
            for (id, best) in bestEstimates(in: session) {
                if series[id] == nil {
                    series[id] = StrengthTrend.Series(exerciseName: best.name, bests: [], latest: endedAt)
                }
                series[id]?.bests.append(best.estimate)
            }
        }
        return Array(series.values)
    }

    // MARK: - Helpers

    /// One finished session's completed working sets among some candidates.
    private struct FinishedGroup {
        let endedAt: Date
        var sets: [LoggedSet]
    }

    private func mySets(of exercise: Exercise) -> [LoggedSet] {
        exercise.loggedSets.filter { $0.performedBy == .me }
    }

    /// Completed working sets among `candidates`, grouped by finished
    /// session, newest session first; each group in set order.
    private func finishedSessions(in candidates: [LoggedSet]) -> [FinishedGroup] {
        var groups: [PersistentIdentifier: FinishedGroup] = [:]
        for set in candidates where set.isCompleted && !set.isWarmup {
            guard let session = set.sessionExercise?.session, let endedAt = session.endedAt else { continue }
            groups[session.persistentModelID, default: FinishedGroup(endedAt: endedAt, sets: [])].sets.append(set)
        }
        return groups.values
            .sorted { $0.endedAt > $1.endedAt }
            .map { FinishedGroup(endedAt: $0.endedAt, sets: $0.sets.sorted(by: Self.isInSetOrder)) }
    }

    /// The highest estimated 1RM per exercise among the user's working sets
    /// in `session`.
    private func bestEstimates(in session: WorkoutSession) -> [PersistentIdentifier: (name: String, estimate: Double)] {
        var bests: [PersistentIdentifier: (name: String, estimate: Double)] = [:]
        for set in session.sets where set.performedBy == .me && set.isCompleted && !set.isWarmup {
            guard let exercise = set.exercise ?? set.sessionExercise?.exercise,
                  let estimate = OneRepMax.epley(weightKg: set.weightKg, reps: set.achievedReps ?? 0) else { continue }
            let id = exercise.persistentModelID
            if estimate > (bests[id]?.estimate ?? 0) {
                bests[id] = (name: exercise.name, estimate: estimate)
            }
        }
        return bests
    }

    /// Exercise position in the workout, then set number.
    private static func isInSetOrder(_ lhs: LoggedSet, _ rhs: LoggedSet) -> Bool {
        let left = (lhs.sessionExercise?.order ?? 0, lhs.setIndex)
        let right = (rhs.sessionExercise?.order ?? 0, rhs.setIndex)
        return left < right
    }

    private static func makeLastPerformance(_ group: FinishedGroup) -> LastPerformance {
        LastPerformance(date: group.endedAt, sets: group.sets.map(performedSet))
    }

    static func performedSet(_ set: LoggedSet) -> PerformedSet {
        PerformedSet(weightKg: set.weightKg, reps: set.achievedReps ?? 0, rir: set.rir)
    }

    static func progressionSet(_ set: LoggedSet) -> ProgressionSet {
        ProgressionSet(
            weightKg: set.weightKg,
            targetReps: set.targetReps,
            achievedReps: set.achievedReps ?? 0,
            rir: set.rir,
            restStatus: set.restStatus
        )
    }
}
