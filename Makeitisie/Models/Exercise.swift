import Foundation
import MakeitisieCore
import SwiftData

/// A movement in the exercise library. Shared by every program that uses it,
/// so history and progression follow the exercise, not the program.
@Model
final class Exercise {
    var name: String = ""
    var primaryMuscleRaw: String = MuscleGroup.fullBody.rawValue
    var equipmentRaw: String = Equipment.other.rawValue
    var categoryRaw: String = ExerciseCategory.isolation.rawValue
    /// Hidden from pickers but kept for history. Exercises with history are
    /// archived instead of deleted.
    var isArchived: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \PlannedExercise.exercise)
    var plannedExercises: [PlannedExercise] = []

    @Relationship(deleteRule: .nullify, inverse: \SessionExercise.exercise)
    var sessionExercises: [SessionExercise] = []

    @Relationship(deleteRule: .nullify, inverse: \LoggedSet.exercise)
    var loggedSets: [LoggedSet] = []

    init(
        name: String,
        primaryMuscle: MuscleGroup,
        equipment: Equipment,
        category: ExerciseCategory,
        createdAt: Date = .now
    ) {
        self.name = name
        self.primaryMuscleRaw = primaryMuscle.rawValue
        self.equipmentRaw = equipment.rawValue
        self.categoryRaw = category.rawValue
        self.createdAt = createdAt
    }

    var primaryMuscle: MuscleGroup {
        get { MuscleGroup(rawValue: primaryMuscleRaw) ?? .fullBody }
        set { primaryMuscleRaw = newValue.rawValue }
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    var category: ExerciseCategory {
        get { ExerciseCategory(rawValue: categoryRaw) ?? .isolation }
        set { categoryRaw = newValue.rawValue }
    }

    /// Derived from `category` so the two can never disagree.
    var isCompound: Bool { category.isCompound }

    /// Key used to match exercises by name (case, accent and spacing insensitive).
    var nameKey: String { ExerciseNameKey.make(name) }
}
