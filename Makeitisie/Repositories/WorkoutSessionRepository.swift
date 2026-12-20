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
        var latestEnd: Date?
        var latestSession: PersistentIdentifier?
        var latestSets: [LoggedSet] = []

        for set in exercise.loggedSets where set.isCompleted && set.performedBy == .me && !set.isWarmup {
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
