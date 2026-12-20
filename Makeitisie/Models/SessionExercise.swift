import Foundation
import MakeitisieCore
import SwiftData

/// An exercise as planned for one specific session.
///
/// A snapshot of the program's `PlannedExercise` taken when the session is
/// created. It lets a session add, remove, reorder or swap exercises without
/// touching the program, and keeps the rep and rest ranges that applied on
/// that day even if the program changes later (the progression engine needs
/// them).
@Model
final class SessionExercise {
    var order: Int = 0
    var repMin: Int = 8
    var repMax: Int = 12
    var restMin: Int = 90
    var restTarget: Int = 120
    var restMax: Int = 180
    var loadIncrementKg: Double = 2.5
    /// True when the exercise was swapped for this session only.
    var isSessionSwap: Bool = false

    var session: WorkoutSession?
    var exercise: Exercise?
    /// The program slot this came from; `nil` for exercises added ad hoc.
    var plannedExercise: PlannedExercise?

    /// Set rows, planned and completed. Planned rows (`completedAt == nil`)
    /// carry the pre-filled weight and target reps.
    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.sessionExercise)
    var sets: [LoggedSet] = []

    init(
        order: Int,
        repRange: RepRange,
        restRange: RestRange,
        loadIncrementKg: Double,
        isSessionSwap: Bool = false
    ) {
        self.order = order
        self.repMin = repRange.min
        self.repMax = repRange.max
        self.restMin = restRange.min
        self.restTarget = restRange.target
        self.restMax = restRange.max
        self.loadIncrementKg = loadIncrementKg
        self.isSessionSwap = isSessionSwap
    }

    var repRange: RepRange {
        get { RepRange(min: repMin, max: repMax) }
        set {
            repMin = newValue.min
            repMax = newValue.max
        }
    }

    var restRange: RestRange {
        get { RestRange(min: restMin, target: restTarget, max: restMax) }
        set {
            restMin = newValue.min
            restTarget = newValue.target
            restMax = newValue.max
        }
    }

    var orderedSets: [LoggedSet] {
        sets.sorted { lhs, rhs in
            lhs.setIndex == rhs.setIndex
                ? lhs.performedByRaw < rhs.performedByRaw
                : lhs.setIndex < rhs.setIndex
        }
    }
}
