import Foundation
import MakeitisieCore
import SwiftData

/// The exercise library. Exercises are matched by `ExerciseNameKey`, so the
/// same movement shares history across programs and imports.
@MainActor
final class ExerciseRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// All exercises sorted by name, optionally including archived ones.
    func all(includeArchived: Bool = false) throws -> [Exercise] {
        let descriptor = FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)])
        let exercises = try context.fetch(descriptor)
        return includeArchived ? exercises : exercises.filter { !$0.isArchived }
    }

    /// Library keyed by normalized name. When duplicates exist (only possible
    /// through manual edits), the oldest exercise wins so history stays stable.
    func libraryIndex() throws -> [String: Exercise] {
        let descriptor = FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.createdAt)])
        var index: [String: Exercise] = [:]
        for exercise in try context.fetch(descriptor) where index[exercise.nameKey] == nil {
            index[exercise.nameKey] = exercise
        }
        return index
    }

    /// Inserts a new exercise. The caller saves the context.
    func insert(
        name: String,
        primaryMuscle: MuscleGroup,
        equipment: Equipment,
        category: ExerciseCategory
    ) -> Exercise {
        let exercise = Exercise(
            name: name,
            primaryMuscle: primaryMuscle,
            equipment: equipment,
            category: category
        )
        context.insert(exercise)
        return exercise
    }
}
