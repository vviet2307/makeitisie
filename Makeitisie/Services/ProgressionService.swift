import Foundation
import MakeitisieCore
import OSLog
import SwiftData

/// Connects the pure `ProgressionEngine` to the user's history: pre-filled
/// rows, exercise card hints, the workout summary's flags and the deload
/// week banner.
///
/// Only the user's own working sets count. Duo partner sets never feed the
/// engine.
///
/// The deload banner's dismissal lives in `UserDefaults` (a small
/// preference, no schema change), keyed by the last finished workout it was
/// dismissed for: a new workout can bring it back.
@MainActor
final class ProgressionService {
    private static let deloadDismissedThroughKey = "progression.deloadWeek.dismissedThrough.v1"
    private static let logger = Logger(subsystem: "Makeitisie", category: "Progression")

    private let sessions: WorkoutSessionRepository
    private let defaults: UserDefaults

    init(sessions: WorkoutSessionRepository, defaults: UserDefaults) {
        self.sessions = sessions
        self.defaults = defaults
    }

    // MARK: - Suggestions

    /// The suggestion for `exercise` under `plan`'s ranges and increment,
    /// from finished workouts only.
    func suggestion(for exercise: Exercise, plan: SessionExercise, plannedSets: Int) -> ProgressionSuggestion? {
        ProgressionEngine.suggest(input(
            plan: plan,
            plannedSets: plannedSets,
            history: sessions.progressionHistory(of: exercise)
        ))
    }

    /// The suggestion for the next workout, with `current` (the user's
    /// completed sets of `exercise` in the workout being finished) counted
    /// as the latest.
    func nextSuggestion(
        for exercise: Exercise,
        plan: SessionExercise,
        plannedSets: Int,
        current: [LoggedSet],
        finishedAt: Date
    ) -> ProgressionSuggestion? {
        let latest = ProgressionSession(
            date: finishedAt,
            sets: current.map(WorkoutSessionRepository.progressionSet)
        )
        return ProgressionEngine.suggest(input(
            plan: plan,
            plannedSets: plannedSets,
            history: [latest] + sessions.progressionHistory(of: exercise)
        ))
    }

    /// Every earlier working set of `exercise`, for personal records.
    func recordHistory(of exercise: Exercise) -> [PerformedSet] {
        sessions.performedSets(of: exercise)
    }

    /// "Missed reps after a short rest. Rest longer next set." while the
    /// latest of `completed` (the user's logged sets of one exercise in this
    /// workout) missed its target after a short rest.
    func liveHint(after completed: [LoggedSet]) -> ProgressionHint? {
        let ordered = completed
            .compactMap { set in set.completedAt.map { (date: $0, set: set) } }
            .sorted { $0.date < $1.date }
            .map { WorkoutSessionRepository.progressionSet($0.set) }
        return ProgressionHint.live(after: ordered)
    }

    private func input(plan: SessionExercise, plannedSets: Int, history: [ProgressionSession]) -> ProgressionInput {
        ProgressionInput(
            repRange: plan.repRange,
            restRange: plan.restRange,
            loadIncrementKg: plan.loadIncrementKg,
            plannedSetCount: plannedSets,
            sessions: history
        )
    }

    // MARK: - Deload week

    /// `true` when strength has dipped on most recent lifts and the user has
    /// not dismissed the banner since their last finished workout. A failed
    /// read hides the banner (it is advice, not data) and is logged.
    func isDeloadWeekDue(now: Date = .now) -> Bool {
        do {
            let series = try sessions.strengthSeries()
            guard StrengthTrend.suggestsDeloadWeek(series, now: now),
                  let latest = series.map(\.latest).max() else { return false }
            guard let dismissedThrough = dismissedThrough() else { return true }
            return latest > dismissedThrough
        } catch {
            Self.logger.error("Strength trend unavailable: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Hides the banner until another workout is finished.
    func dismissDeloadWeek() throws {
        guard let latest = try sessions.strengthSeries().map(\.latest).max() else { return }
        defaults.set(latest.timeIntervalSinceReferenceDate, forKey: Self.deloadDismissedThroughKey)
    }

    private func dismissedThrough() -> Date? {
        guard defaults.object(forKey: Self.deloadDismissedThroughKey) != nil else { return nil }
        return Date(timeIntervalSinceReferenceDate: defaults.double(forKey: Self.deloadDismissedThroughKey))
    }
}
