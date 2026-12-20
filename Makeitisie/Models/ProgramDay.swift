import Foundation
import MakeitisieCore
import SwiftData

/// One day of a program's rotation, e.g. "Upper A".
@Model
final class ProgramDay {
    var name: String = ""
    /// Position in the program's rotation, starting at 0.
    var order: Int = 0
    /// Raw values of `MuscleGroup`. Stored as strings so new cases never break
    /// existing stores.
    var muscleGroupsRaw: [String] = []

    var program: Program?

    @Relationship(deleteRule: .cascade, inverse: \PlannedExercise.day)
    var exercises: [PlannedExercise] = []

    /// Sessions that trained this day. Nullified (not deleted) when the day is
    /// removed, so workout history survives program edits.
    @Relationship(deleteRule: .nullify, inverse: \WorkoutSession.programDay)
    var sessions: [WorkoutSession] = []

    init(name: String, order: Int, muscleGroups: [MuscleGroup]) {
        self.name = name
        self.order = order
        self.muscleGroupsRaw = muscleGroups.map(\.rawValue)
    }

    var muscleGroups: [MuscleGroup] {
        get { muscleGroupsRaw.compactMap(MuscleGroup.init(rawValue:)) }
        set { muscleGroupsRaw = newValue.map(\.rawValue) }
    }

    var orderedExercises: [PlannedExercise] {
        exercises.sorted { $0.order < $1.order }
    }

    /// "Upper A: Chest / Back / Shoulders"
    var focusDescription: String {
        let groups = muscleGroups.displayList
        return groups.isEmpty ? name : "\(name): \(groups)"
    }
}
