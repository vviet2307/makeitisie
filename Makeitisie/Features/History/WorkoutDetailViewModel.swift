import Foundation
import MakeitisieCore
import Observation
import SwiftData

/// One finished workout: correct or delete its sets, edit its notes, or
/// delete it.
@MainActor
@Observable
final class WorkoutDetailViewModel {
    private(set) var workout: WorkoutRecord?
    private(set) var weightUnit: WeightUnit = .kg
    private(set) var weightStepper = WeightStepper(unit: .kg, step: 2.5)
    private(set) var loadFailure: String?
    private(set) var savedCount = 0
    private(set) var deletedCount = 0
    /// The workout is gone: the screen closes.
    private(set) var isDeleted = false
    var notes = ""
    var deletion = PresentedItem<WorkoutRecord>()
    var errorAlert = ErrorAlert()

    private let workoutID: PersistentIdentifier
    private let history: WorkoutHistoryService
    private let settings: SettingsRepository

    init(workoutID: PersistentIdentifier, services: AppServices) {
        self.workoutID = workoutID
        history = services.history
        settings = services.settings
    }

    func load() {
        guard !isDeleted else { return }
        do {
            let preferences = try settings.current()
            weightUnit = preferences.weightUnit
            weightStepper = WeightStepper(unit: preferences.weightUnit, stepKilograms: preferences.weightStepKg)
            let loaded = try history.workout(workoutID)
            workout = loaded
            notes = loaded.notes
            loadFailure = nil
        } catch {
            loadFailure = error.localizedDescription
        }
    }

    /// - Returns: `true` when saved, so the editor can close.
    func save(_ draft: SetCorrection) -> Bool {
        change {
            try history.update(draft.setID, in: workoutID, weightKg: draft.weightKg, reps: draft.reps, rir: draft.rir)
            savedCount += 1
        }
    }

    @discardableResult
    func deleteSet(_ setID: PersistentIdentifier) -> Bool {
        change {
            try history.deleteSet(setID, in: workoutID)
            deletedCount += 1
        }
    }

    /// Saves the notes if they changed; called as the field loses focus and
    /// as the screen closes.
    func commitNotes() {
        guard let workout, !isDeleted, notes != workout.notes else { return }
        change { try history.updateNotes(notes, of: workoutID) }
    }

    func deleteWorkout() {
        do {
            try history.delete(workoutID)
            isDeleted = true
        } catch {
            errorAlert.show(error)
        }
    }

    /// "80 kg × 8", "Bodyweight × 12"
    func valueText(for set: WorkoutRecord.SetEntry, in entry: WorkoutRecord.Entry) -> String {
        "\(weightText(set.weightKg, isBodyweight: entry.isBodyweight)) × \(set.reps)"
    }

    func weightText(_ kilograms: Double, isBodyweight: Bool) -> String {
        kilograms == 0 && isBodyweight ? "Bodyweight" : WeightFormatter.string(fromKilograms: kilograms, unit: weightUnit)
    }

    @discardableResult
    private func change(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            // Typed notes that aren't saved yet stay in the field.
            let typed = notes
            let hadUnsavedNotes = typed != workout?.notes
            workout = try history.workout(workoutID)
            notes = hadUnsavedNotes && typed.trimmingCharacters(in: .whitespacesAndNewlines) != workout?.notes
                ? typed
                : workout?.notes ?? ""
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }
}

/// The values being corrected; applied only on Save.
struct SetCorrection: Identifiable, Equatable {
    let setID: PersistentIdentifier
    let title: String
    let isBodyweight: Bool
    var weightKg: Double
    var reps: Int
    var rir: Int?

    var id: PersistentIdentifier { setID }

    init(set: WorkoutRecord.SetEntry, entry: WorkoutRecord.Entry) {
        setID = set.id
        title = "\(set.exerciseName ?? entry.name) · Set \(set.number)"
        isBodyweight = entry.isBodyweight
        weightKg = set.weightKg
        reps = set.reps
        rir = set.rir
    }
}
