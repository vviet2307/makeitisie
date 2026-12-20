import Foundation
import MakeitisieCore
import OSLog
import SwiftData

/// A rest-target suggestion for one program slot, ready to show.
struct PendingRestSuggestion: Identifiable {
    let slot: PlannedExercise
    let suggestion: RestTargetSuggestion

    var id: PersistentIdentifier { slot.persistentModelID }
}

/// Learns rest targets from the rests the user actually takes.
///
/// After a workout, each program exercise with three or more sessions of
/// history may get a suggestion ("You usually rest 3:20 on Squat. Set target
/// to 3:15?"). Accepting changes the program slot's target; dismissing it is
/// remembered so the same suggestion does not come back. Nothing ever
/// changes without the user's tap.
///
/// Dismissals live in `UserDefaults`, keyed by exercise name, rather than in
/// the SwiftData store: they are small preferences, and keeping them out of
/// the data model avoids a schema migration.
@MainActor
final class RestSuggestionService {
    private static let dismissalsKey = "restSuggestions.dismissed.v1"
    private static let logger = Logger(subsystem: "Makeitisie", category: "RestSuggestions")

    private let sessions: WorkoutSessionRepository
    private let programEditing: ProgramEditingService
    private let defaults: UserDefaults

    init(sessions: WorkoutSessionRepository, programEditing: ProgramEditingService, defaults: UserDefaults) {
        self.sessions = sessions
        self.programEditing = programEditing
        self.defaults = defaults
    }

    /// Suggestions for the program exercises trained in `session`, in
    /// workout order, minus the ones the user already dismissed.
    func suggestions(after session: WorkoutSession) -> [PendingRestSuggestion] {
        let dismissals = loadDismissals()
        var seen = Set<PersistentIdentifier>()
        var pending: [PendingRestSuggestion] = []
        for sessionExercise in session.orderedExercises {
            guard let slot = sessionExercise.plannedExercise,
                  let exercise = slot.exercise,
                  seen.insert(slot.persistentModelID).inserted,
                  let suggestion = RestTargetSuggestion.make(
                      exerciseName: exercise.name,
                      range: slot.restRange,
                      sessions: sessions.restHistory(of: exercise)
                  ),
                  !suggestion.isSilenced(by: dismissals[ExerciseNameKey.make(exercise.name)])
            else { continue }
            pending.append(PendingRestSuggestion(slot: slot, suggestion: suggestion))
        }
        return pending
    }

    /// Sets the slot's rest target to the suggested value, inside its range.
    func accept(_ pending: PendingRestSuggestion) throws {
        let slot = pending.slot
        try programEditing.update(
            slot,
            sets: slot.targetSets,
            repRange: slot.repRange,
            restRange: pending.suggestion.applied(to: slot.restRange),
            loadIncrementKg: slot.loadIncrementKg
        )
        if let name = slot.exercise?.name {
            var dismissals = loadDismissals()
            dismissals.removeValue(forKey: ExerciseNameKey.make(name))
            saveDismissals(dismissals)
        }
    }

    func dismiss(_ pending: PendingRestSuggestion) {
        var dismissals = loadDismissals()
        dismissals[ExerciseNameKey.make(pending.suggestion.exerciseName)] = pending.suggestion.dismissal
        saveDismissals(dismissals)
    }

    // MARK: - Storage

    private func loadDismissals() -> [String: RestSuggestionDismissal] {
        guard let data = defaults.data(forKey: Self.dismissalsKey) else { return [:] }
        do {
            return try JSONDecoder().decode([String: RestSuggestionDismissal].self, from: data)
        } catch {
            // Worst case a dismissed suggestion shows once more.
            Self.logger.error("Discarding unreadable dismissals: \(error.localizedDescription, privacy: .public)")
            defaults.removeObject(forKey: Self.dismissalsKey)
            return [:]
        }
    }

    private func saveDismissals(_ dismissals: [String: RestSuggestionDismissal]) {
        do {
            defaults.set(try JSONEncoder().encode(dismissals), forKey: Self.dismissalsKey)
        } catch {
            Self.logger.error("Could not save dismissals: \(error.localizedDescription, privacy: .public)")
        }
    }
}
