import Foundation
import MakeitisieCore
import Observation

/// Fields for a new library exercise.
struct NewExerciseDraft: Equatable {
    var name: String
    var primaryMuscle: MuscleGroup = .chest
    var equipment: Equipment = .barbell
    var category: ExerciseCategory = .accessoryCompound

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Searchable exercise library grouped by primary muscle, with creation of
/// new exercises.
@MainActor
@Observable
final class ExercisePickerViewModel {
    struct MuscleSection: Identifiable {
        let muscle: MuscleGroup
        let exercises: [Exercise]

        var id: MuscleGroup { muscle }
    }

    var query = ""
    var errorAlert = ErrorAlert()
    private(set) var exercises: [Exercise] = []

    private let repository: ExerciseRepository

    init(repository: ExerciseRepository) {
        self.repository = repository
    }

    func load() {
        do {
            exercises = try repository.all()
        } catch {
            errorAlert.show(error)
        }
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Matches anywhere in the name, ignoring case, accents and spacing.
    var sections: [MuscleSection] {
        let key = ExerciseNameKey.make(trimmedQuery)
        let matches = key.isEmpty ? exercises : exercises.filter { $0.nameKey.contains(key) }
        return MuscleGroup.allCases.compactMap { muscle in
            let group = matches.filter { $0.primaryMuscle == muscle }
            return group.isEmpty ? nil : MuscleSection(muscle: muscle, exercises: group)
        }
    }

    /// Offer "Create …" when the search text isn't an existing exercise.
    var canCreateFromQuery: Bool {
        let key = ExerciseNameKey.make(trimmedQuery)
        return !key.isEmpty && !exercises.contains { $0.nameKey == key }
    }

    /// - Returns: The new exercise, or the existing one with the same name.
    func create(_ draft: NewExerciseDraft) -> Exercise? {
        do {
            let exercise = try repository.create(
                name: draft.trimmedName,
                primaryMuscle: draft.primaryMuscle,
                equipment: draft.equipment,
                category: draft.category
            )
            exercises = try repository.all()
            return exercise
        } catch {
            errorAlert.show(error)
            return nil
        }
    }
}
