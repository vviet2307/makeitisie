import Foundation
import MakeitisieCore
import SwiftData

enum ExerciseLibraryError: LocalizedError, Equatable {
    case invalidName(ClosedRange<Int>)

    var errorDescription: String? {
        switch self {
        case let .invalidName(range):
            "Exercise names must be \(range.lowerBound)–\(range.upperBound) characters."
        }
    }
}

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

    /// Adds an exercise to the library and saves. A name that already exists
    /// (ignoring case, accents and spacing) returns the existing exercise,
    /// un-archived, so history is never split across duplicates.
    func create(
        name: String,
        primaryMuscle: MuscleGroup,
        equipment: Equipment,
        category: ExerciseCategory
    ) throws -> Exercise {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lengthLimit = ProgramDocumentValidator.Limits.nameLength
        guard lengthLimit.contains(trimmed.count) else {
            throw ExerciseLibraryError.invalidName(lengthLimit)
        }
        return try context.saveChanges {
            if let existing = try libraryIndex()[ExerciseNameKey.make(trimmed)] {
                existing.isArchived = false
                return existing
            }
            return insert(name: trimmed, primaryMuscle: primaryMuscle, equipment: equipment, category: category)
        }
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
