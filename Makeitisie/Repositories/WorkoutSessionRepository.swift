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
        latestSession(in: exercise.loggedSets.filter { $0.performedBy == .me })
    }

    /// The same for a Duo partner, from the sets saved to their profile
    /// (only when they keep a history).
    func lastPerformance(of exercise: Exercise, by partner: Partner) -> LastPerformance? {
        let exerciseID = exercise.persistentModelID
        return latestSession(in: partner.loggedSets.filter {
            $0.performedBy == .partner && $0.exercise?.persistentModelID == exerciseID
        })
    }

    /// Rests the user took between sets of `exercise`, one array per
    /// finished session, newest session first. Feeds rest-target
    /// suggestions.
    func restHistory(of exercise: Exercise) -> [[TimeInterval]] {
        var bySession: [PersistentIdentifier: (endedAt: Date, sets: [(completedAt: Date, restBefore: TimeInterval?)])] = [:]
        for set in exercise.loggedSets where set.performedBy == .me && !set.isWarmup {
            guard let completedAt = set.completedAt,
                  let session = set.sessionExercise?.session,
                  let endedAt = session.endedAt else { continue }
            bySession[session.persistentModelID, default: (endedAt: endedAt, sets: [])]
                .sets.append((completedAt: completedAt, restBefore: set.restBefore))
        }
        return bySession.values
            .sorted { $0.endedAt > $1.endedAt }
            .map { RestTargetSuggestion.restsBetweenSets($0.sets) }
    }

    /// Completed working sets of the most recent finished session among
    /// `candidates`, in set order.
    private func latestSession(in candidates: [LoggedSet]) -> LastPerformance? {
        var latestEnd: Date?
        var latestSession: PersistentIdentifier?
        var latestSets: [LoggedSet] = []

        for set in candidates where set.isCompleted && !set.isWarmup {
            guard let session = set.sessionExercise?.session, let endedAt = session.endedAt else { continue }
            if session.persistentModelID == latestSession {
                latestSets.append(set)
            } else if latestEnd.map({ endedAt > $0 }) ?? true {
                latestEnd = endedAt
                latestSession = session.persistentModelID
                latestSets = [set]
            }
        }

        guard let latestEnd, !latestSets.isEmpty else { return nil }
        let sets = latestSets
            .sorted { $0.setIndex < $1.setIndex }
            .map { PerformedSet(weightKg: $0.weightKg, reps: $0.achievedReps ?? 0, rir: $0.rir) }
        return LastPerformance(date: latestEnd, sets: sets)
    }
}
