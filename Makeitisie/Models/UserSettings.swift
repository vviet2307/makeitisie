import Foundation
import MakeitisieCore
import SwiftData

/// App-wide preferences. A single record, created on first launch by
/// `SettingsRepository`.
@Model
final class UserSettings {
    var createdAt: Date = Date.now
    /// Version of the built-in seed data already applied (0 = none).
    var seedVersion: Int = 0

    // MARK: Display
    var appearanceRaw: String = AppearancePreference.dark.rawValue
    var weightUnitRaw: String = WeightUnit.kg.rawValue

    // MARK: Training defaults
    /// Weight stepper step on set rows, in kg.
    var weightStepKg: Double = 2.5
    var upperBodyIncrementKg: Double = 2.5
    var lowerBodyCompoundIncrementKg: Double = 5
    var heavyCompoundRestMin: Int = 120
    var heavyCompoundRestTarget: Int = 180
    var heavyCompoundRestMax: Int = 240
    var accessoryCompoundRestMin: Int = 90
    var accessoryCompoundRestTarget: Int = 120
    var accessoryCompoundRestMax: Int = 180
    var isolationRestMin: Int = 60
    var isolationRestTarget: Int = 90
    var isolationRestMax: Int = 120

    // MARK: Goals
    var weeklyGymTarget: Int = 4
    /// Planned gym weekdays, `Calendar` numbering (1 = Sunday … 7 = Saturday).
    /// Used for "planned but missed" days and gym reminders.
    var plannedWeekdays: [Int] = [2, 3, 5, 6]
    var weeklyCardioTargetMinutes: Int = 150
    var dailyStepGoal: Int = 8_000

    // MARK: Profile (heart-rate zones, calorie estimates)
    var birthYear: Int?
    var sexRaw: String?
    var heightCm: Double?
    /// Overrides the Tanaka estimate (208 − 0.7 × age).
    var maxHeartRateOverride: Int?
    /// Share of cardio kcal added back to the budget: 0, 0.5 or 1.
    var cardioKcalAddBackRaw: Double = CardioKcalAddBack.off.rawValue

    // MARK: Notifications
    var restNotificationsEnabled: Bool = true
    var gymReminderEnabled: Bool = false
    /// Minutes after midnight, e.g. 17:30 → 1050.
    var gymReminderMinuteOfDay: Int = 17 * 60
    var proteinReminderEnabled: Bool = false
    var proteinReminderMinuteOfDay: Int = 20 * 60
    /// Permission is requested the first time a rest timer starts.
    var hasRequestedNotificationPermission: Bool = false

    init(createdAt: Date = .now) {
        self.createdAt = createdAt
    }

    var appearance: AppearancePreference {
        get { AppearancePreference(rawValue: appearanceRaw) ?? .dark }
        set { appearanceRaw = newValue.rawValue }
    }

    var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .kg }
        set { weightUnitRaw = newValue.rawValue }
    }

    var sex: BiologicalSex? {
        get { sexRaw.flatMap(BiologicalSex.init(rawValue:)) }
        set { sexRaw = newValue?.rawValue }
    }

    var cardioKcalAddBack: CardioKcalAddBack {
        get { CardioKcalAddBack(rawValue: cardioKcalAddBackRaw) ?? .off }
        set { cardioKcalAddBackRaw = newValue.rawValue }
    }

    /// Defaults applied to new exercises and to imported files that omit
    /// rest ranges or increments.
    var trainingDefaults: TrainingDefaults {
        TrainingDefaults(
            heavyCompoundRest: RestRange(
                min: heavyCompoundRestMin,
                target: heavyCompoundRestTarget,
                max: heavyCompoundRestMax
            ),
            accessoryCompoundRest: RestRange(
                min: accessoryCompoundRestMin,
                target: accessoryCompoundRestTarget,
                max: accessoryCompoundRestMax
            ),
            isolationRest: RestRange(
                min: isolationRestMin,
                target: isolationRestTarget,
                max: isolationRestMax
            ),
            upperBodyIncrementKg: upperBodyIncrementKg,
            lowerBodyCompoundIncrementKg: lowerBodyCompoundIncrementKg
        )
    }
}
