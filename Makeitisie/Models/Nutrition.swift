import Foundation
import MakeitisieCore
import SwiftData

/// One logged food. The day it counts toward is derived from `loggedAt`.
@Model
final class FoodEntry {
    var loggedAt: Date = Date.now
    var name: String = ""
    var kcal: Int = 0
    var proteinG: Double = 0
    var fatG: Double = 0

    /// The reusable food this entry was added from, if any.
    var savedFood: SavedFood?

    init(loggedAt: Date = .now, name: String, kcal: Int, proteinG: Double, fatG: Double) {
        self.loggedAt = loggedAt
        self.name = name
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
    }
}

/// A reusable food for one-tap re-adding. `lastUsedAt` and `useCount` drive
/// the "recent" list.
@Model
final class SavedFood {
    var name: String = ""
    var kcal: Int = 0
    var proteinG: Double = 0
    var fatG: Double = 0
    var createdAt: Date = Date.now
    var lastUsedAt: Date?
    var useCount: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \FoodEntry.savedFood)
    var entries: [FoodEntry] = []

    init(name: String, kcal: Int, proteinG: Double, fatG: Double, createdAt: Date = .now) {
        self.name = name
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
        self.createdAt = createdAt
    }
}

/// Daily macro targets plus the inputs used to compute them.
///
/// Targets are versioned by `effectiveFrom`: changing them inserts a new
/// record, so past days are still evaluated against the targets that applied
/// then.
@Model
final class NutritionTargets {
    var effectiveFrom: Date = Date.now
    var kcal: Int = 2_000
    /// A minimum to reach, not a cap.
    var proteinG: Int = 150
    /// A cap.
    var fatG: Int = 60
    /// True when entered by hand rather than computed by the helper.
    var isManual: Bool = true

    // Calculator inputs (nil when targets were entered manually).
    var bodyWeightKg: Double?
    var goalWeightKg: Double?
    var heightCm: Double?
    var age: Int?
    var sexRaw: String?
    var activityLevelRaw: String?
    var deficitKcal: Int?
    var proteinPerKg: Double?
    var fatPercentOfCalories: Double?

    init(effectiveFrom: Date = .now, kcal: Int, proteinG: Int, fatG: Int, isManual: Bool = true) {
        self.effectiveFrom = effectiveFrom
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
        self.isManual = isManual
    }

    var sex: BiologicalSex? {
        get { sexRaw.flatMap(BiologicalSex.init(rawValue:)) }
        set { sexRaw = newValue?.rawValue }
    }

    var activityLevel: ActivityLevel? {
        get { activityLevelRaw.flatMap(ActivityLevel.init(rawValue:)) }
        set { activityLevelRaw = newValue?.rawValue }
    }
}
