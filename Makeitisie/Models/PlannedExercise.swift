import Foundation
import MakeitisieCore
import SwiftData

/// An exercise slot in a program day: what to do, how many sets, which rep
/// range, how long to rest and how much load to add when progressing.
@Model
final class PlannedExercise {
    var order: Int = 0
    var targetSets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12
    /// Rest range in seconds. See `RestRange`.
    var restMin: Int = 90
    var restTarget: Int = 120
    var restMax: Int = 180
    var loadIncrementKg: Double = 2.5

    var exercise: Exercise?
    var day: ProgramDay?

    /// Session snapshots created from this slot. Nullified on delete so past
    /// sessions keep their own copy of the plan.
    @Relationship(deleteRule: .nullify, inverse: \SessionExercise.plannedExercise)
    var sessionExercises: [SessionExercise] = []

    init(
        order: Int,
        targetSets: Int,
        repRange: RepRange,
        restRange: RestRange,
        loadIncrementKg: Double
    ) {
        self.order = order
        self.targetSets = targetSets
        self.repMin = repRange.min
        self.repMax = repRange.max
        self.restMin = restRange.min
        self.restTarget = restRange.target
        self.restMax = restRange.max
        self.loadIncrementKg = loadIncrementKg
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
}
