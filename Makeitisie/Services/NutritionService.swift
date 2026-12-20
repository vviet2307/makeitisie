import Foundation
import MakeitisieCore
import SwiftData

/// One day of food: entries, totals and the targets in effect.
struct NutritionDay {
    /// Start of the day.
    let date: Date
    /// Oldest first.
    let entries: [FoodEntry]
    let eaten: Macros
    /// `nil` until targets are set.
    let targets: MacroTargets?
    /// Estimated calories burned in cardio sessions that started that day.
    let cardioKcal: Int
    /// The share of cardio calories added to the calorie target.
    let addBack: CardioKcalAddBack

    var budget: MacroBudget? {
        targets.map { MacroBudget(targets: $0, eaten: eaten, cardioKcal: cardioKcal, addBack: addBack) }
    }
}

/// What the targets screen starts from.
struct TargetsSetup: Equatable {
    /// Current targets, or the starting ones when none are set.
    let targets: MacroTargets
    let hasTargets: Bool
    /// The current targets were entered by hand.
    let isManual: Bool
    /// The helper's inputs: the last ones used, or the profile, the latest
    /// weigh-in and defaults.
    let inputs: TargetInputs
}

/// Logging food, saved foods and targets. Each operation is one atomic
/// save, followed by `onChange` (the protein reminder reschedules on it).
@MainActor
final class NutritionService {
    /// Defaults for the targets helper when nothing is known yet.
    static let defaultHeightCm = 175.0
    static let defaultAge = 30

    var onChange: (@MainActor () -> Void)?

    private let context: ModelContext
    private let repository: NutritionRepository
    private let settings: SettingsRepository
    private let bodyWeight: any BodyWeightSource
    private let cardio: CardioRepository
    private let calendar: Calendar

    init(
        context: ModelContext,
        repository: NutritionRepository,
        settings: SettingsRepository,
        bodyWeight: any BodyWeightSource,
        cardio: CardioRepository,
        calendar: Calendar = .current
    ) {
        self.context = context
        self.repository = repository
        self.settings = settings
        self.bodyWeight = bodyWeight
        self.cardio = cardio
        self.calendar = calendar
    }

    // MARK: - Reading

    func day(_ date: Date) throws -> NutritionDay {
        let entries = try repository.entries(on: date)
        let cardioRecords = try cardio.finishedSessions(on: date).compactMap(\.record)
        return NutritionDay(
            date: calendar.startOfDay(for: date),
            entries: entries,
            eaten: entries.reduce(Macros.zero) { $0 + $1.macros },
            targets: try targets(on: date),
            cardioKcal: CardioStats.kcal(on: date, from: cardioRecords, calendar: calendar),
            addBack: try settings.current().cardioKcalAddBack
        )
    }

    /// Eating under maintenance on `date`: calculator targets always are;
    /// manual ones when they sit under the profile's maintenance (lightly
    /// active) and height, sex, age and a weigh-in are known.
    func isInDeficit(on date: Date) throws -> Bool {
        guard let version = try repository.targets(on: date) else { return false }
        guard version.isManual else { return (version.deficitKcal ?? 0) > 0 }
        let profile = try settings.current()
        guard let height = profile.heightCm, let sex = profile.sex, let birthYear = profile.birthYear,
              let weight = try latestBodyWeight() else { return false }
        let age = calendar.component(.year, from: date) - birthYear
        guard TargetCalculator.ageRange.contains(age) else { return false }
        let maintenance = TargetCalculator.maintenanceKcal(
            weightKg: weight,
            heightCm: height,
            age: age,
            sex: sex,
            activityLevel: .lightlyActive
        )
        return version.kcal < maintenance
    }

    func targets(on date: Date) throws -> MacroTargets? {
        try repository.targets(on: date).map { MacroTargets(kcal: $0.kcal, proteinG: $0.proteinG, fatG: $0.fatG) }
    }

    /// The earliest day the day switcher can show: first launch or the first
    /// entry, whichever is earlier.
    func firstDay() throws -> Date {
        let createdAt = try settings.current().createdAt
        let earliest = try repository.earliestEntryDate().map { min($0, createdAt) } ?? createdAt
        return calendar.startOfDay(for: earliest)
    }

    /// Saved foods, last used first.
    func recentFoods(limit: Int = 12) throws -> [SavedFood] {
        Array(try repository.savedFoods().prefix(max(0, limit)))
    }

    // MARK: - Logging

    /// Logs a typed food on `day` (now for today, midday for an earlier day).
    /// With `saveAsFood` and a name, the food is saved for one-tap re-adding;
    /// a saved food with the same name takes the new values.
    @discardableResult
    func log(_ draft: FoodDraft, on day: Date, saveAsFood: Bool, now: Date = .now) throws -> FoodEntry {
        let valid = try draft.validated()
        try ensureNotFuture(day, now: now)
        let entry = try context.saveChanges {
            var food: SavedFood?
            if saveAsFood, !valid.name.isEmpty {
                if let existing = try repository.savedFood(named: valid.name) {
                    existing.name = valid.name
                    existing.kcal = valid.macros.kcal
                    existing.proteinG = valid.macros.proteinG
                    existing.fatG = valid.macros.fatG
                    food = existing
                } else {
                    food = repository.insertSavedFood(valid, now: now)
                }
            }
            let entry = repository.insertEntry(valid, loggedAt: FoodEntryRules.loggedAt(on: day, now: now, calendar: calendar), food: food)
            if let food {
                markUsed(food, now: now)
            }
            return entry
        }
        onChange?()
        return entry
    }

    /// Re-adds a saved food with its current values: the entry keeps them
    /// even if the food changes later.
    @discardableResult
    func add(_ food: SavedFood, on day: Date, now: Date = .now) throws -> FoodEntry {
        try ensureNotFuture(day, now: now)
        let draft = FoodDraft(name: food.name, macros: food.macros)
        let entry = try context.saveChanges {
            let entry = repository.insertEntry(draft, loggedAt: FoodEntryRules.loggedAt(on: day, now: now, calendar: calendar), food: food)
            markUsed(food, now: now)
            return entry
        }
        onChange?()
        return entry
    }

    /// Deletes an entry; its saved food counts one use fewer.
    func delete(_ entry: FoodEntry) throws {
        try context.saveChanges {
            if let food = entry.savedFood {
                food.useCount = max(0, food.useCount - 1)
            }
            repository.delete(entry)
        }
        onChange?()
    }

    /// Removes a food from the saved list. Entries logged from it keep their
    /// values.
    func delete(_ food: SavedFood) throws {
        try context.saveChanges {
            repository.delete(food)
        }
        onChange?()
    }

    // MARK: - Targets

    func targetsSetup(now: Date = .now) throws -> TargetsSetup {
        let current = try repository.targets(on: now)
        let targets = current.map { MacroTargets(kcal: $0.kcal, proteinG: $0.proteinG, fatG: $0.fatG) }
        return TargetsSetup(
            targets: targets ?? .starting,
            hasTargets: current != nil,
            isManual: current?.isManual ?? true,
            inputs: try storedInputs(current) ?? defaultInputs(now: now)
        )
    }

    /// Saves targets entered by hand, effective today.
    func saveManualTargets(_ targets: MacroTargets, now: Date = .now) throws {
        let clamped = targets.clamped
        try context.saveChanges {
            let version = try repository.stageTargets(clamped, on: now)
            version.isManual = true
            Self.clearInputs(of: version)
        }
        onChange?()
    }

    /// Saves the helper's suggestion with the inputs behind it, effective
    /// today, and keeps height, age and sex in the profile for later use
    /// (heart-rate zones, cardio estimates).
    func saveSuggestedTargets(_ suggestion: TargetSuggestion, inputs: TargetInputs, now: Date = .now) throws {
        guard TargetCalculator.isValid(inputs) else { throw NutritionError.invalidInputs }
        let profile = try settings.current()
        try context.saveChanges {
            let version = try repository.stageTargets(suggestion.targets.clamped, on: now)
            version.isManual = false
            version.bodyWeightKg = inputs.bodyWeightKg
            version.goalWeightKg = inputs.goalWeightKg
            version.heightCm = inputs.heightCm
            version.age = inputs.age
            version.sex = inputs.sex
            version.activityLevel = inputs.activityLevel
            version.deficitKcal = inputs.deficitKcal
            version.proteinPerKg = inputs.proteinPerKg
            version.fatPercentOfCalories = (inputs.fatShare * 100).rounded()

            profile.heightCm = inputs.heightCm
            profile.sex = inputs.sex
            profile.birthYear = calendar.component(.year, from: now) - inputs.age
        }
        onChange?()
    }

    // MARK: - Helpers

    private func markUsed(_ food: SavedFood, now: Date) {
        food.lastUsedAt = now
        food.useCount += 1
    }

    private func ensureNotFuture(_ day: Date, now: Date) throws {
        guard calendar.startOfDay(for: day) <= calendar.startOfDay(for: now) else {
            throw NutritionError.futureDay
        }
    }

    /// The inputs saved with calculated targets. Protein's basis isn't
    /// stored: it was goal weight when the target matches goal weight × g/kg.
    private func storedInputs(_ version: NutritionTargets?) throws -> TargetInputs? {
        guard let version, !version.isManual,
              let weight = version.bodyWeightKg, let height = version.heightCm, let age = version.age,
              let sex = version.sex, let activity = version.activityLevel else { return nil }
        let perKg = version.proteinPerKg ?? TargetCalculator.defaultProteinPerKg
        let usedGoal = version.goalWeightKg.map { Int(($0 * perKg).rounded()) == version.proteinG && $0 != weight } ?? false
        return TargetInputs(
            bodyWeightKg: try latestBodyWeight() ?? weight,
            goalWeightKg: version.goalWeightKg,
            heightCm: height,
            age: age,
            sex: sex,
            activityLevel: activity,
            deficitKcal: version.deficitKcal ?? TargetCalculator.defaultDeficitKcal,
            proteinPerKg: perKg,
            proteinBasis: usedGoal ? .goalWeight : .bodyWeight,
            fatShare: (version.fatPercentOfCalories ?? TargetCalculator.defaultFatShare * 100) / 100
        )
    }

    private func defaultInputs(now: Date) throws -> TargetInputs {
        let profile = try settings.current()
        let year = calendar.component(.year, from: now)
        let age = profile.birthYear.map { year - $0 } ?? Self.defaultAge
        return TargetInputs(
            bodyWeightKg: try latestBodyWeight() ?? BodyWeightRules.defaultKilograms,
            goalWeightKg: nil,
            heightCm: profile.heightCm ?? Self.defaultHeightCm,
            age: min(max(age, TargetCalculator.ageRange.lowerBound), TargetCalculator.ageRange.upperBound),
            sex: profile.sex ?? .male,
            activityLevel: .lightlyActive
        )
    }

    private func latestBodyWeight() throws -> Double? {
        try bodyWeight.samples().last?.kg
    }

    private static func clearInputs(of version: NutritionTargets) {
        version.bodyWeightKg = nil
        version.goalWeightKg = nil
        version.heightCm = nil
        version.age = nil
        version.sex = nil
        version.activityLevel = nil
        version.deficitKcal = nil
        version.proteinPerKg = nil
        version.fatPercentOfCalories = nil
    }
}

enum NutritionError: LocalizedError, Equatable {
    case invalidInputs
    case futureDay

    var errorDescription: String? {
        switch self {
        case .invalidInputs:
            "Check the inputs: one is outside its range."
        case .futureDay:
            "Food can't be logged for a day that hasn't happened yet."
        }
    }
}
