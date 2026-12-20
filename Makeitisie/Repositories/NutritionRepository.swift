import Foundation
import MakeitisieCore
import SwiftData

/// Food entries, saved foods and versioned targets. Changes are staged
/// here; `NutritionService` saves each operation as one unit.
@MainActor
final class NutritionRepository {
    private let context: ModelContext
    private let calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar
    }

    // MARK: - Entries

    /// Entries logged on `date`'s calendar day, oldest first.
    func entries(on date: Date) throws -> [FoodEntry] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: #Predicate<FoodEntry> { $0.loggedAt >= start && $0.loggedAt < end },
            sortBy: [SortDescriptor(\.loggedAt)]
        )
        return try context.fetch(descriptor)
    }

    func earliestEntryDate() throws -> Date? {
        var descriptor = FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.loggedAt)])
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first?.loggedAt
    }

    /// Stages a new entry with the draft's values, linked to `food`.
    func insertEntry(_ draft: FoodDraft, loggedAt: Date, food: SavedFood?) -> FoodEntry {
        let entry = FoodEntry(
            loggedAt: loggedAt,
            name: draft.name,
            kcal: draft.macros.kcal,
            proteinG: draft.macros.proteinG,
            fatG: draft.macros.fatG
        )
        context.insert(entry)
        entry.savedFood = food
        return entry
    }

    func delete(_ entry: FoodEntry) {
        context.delete(entry)
    }

    // MARK: - Saved foods

    /// Every saved food, ranked for the "recent" list.
    func savedFoods() throws -> [SavedFood] {
        try context.fetch(FetchDescriptor<SavedFood>())
            .sorted { FoodUsage.isRankedBefore($0.usage, $1.usage) }
    }

    /// The saved food with the same name, ignoring case, accents and spacing.
    func savedFood(named name: String) throws -> SavedFood? {
        let key = FoodEntryRules.nameKey(name)
        guard !key.isEmpty else { return nil }
        let descriptor = FetchDescriptor<SavedFood>(sortBy: [SortDescriptor(\.createdAt)])
        return try context.fetch(descriptor).first { FoodEntryRules.nameKey($0.name) == key }
    }

    func insertSavedFood(_ draft: FoodDraft, now: Date) -> SavedFood {
        let food = SavedFood(
            name: draft.name,
            kcal: draft.macros.kcal,
            proteinG: draft.macros.proteinG,
            fatG: draft.macros.fatG,
            createdAt: now
        )
        context.insert(food)
        return food
    }

    func delete(_ food: SavedFood) {
        context.delete(food)
    }

    // MARK: - Targets

    /// Every targets version, oldest first.
    func targetVersions() throws -> [NutritionTargets] {
        try context.fetch(FetchDescriptor<NutritionTargets>(sortBy: [SortDescriptor(\.effectiveFrom)]))
    }

    /// The version in effect on `date`'s day: the latest one starting on or
    /// before it. Days before the first version use the first version.
    func targets(on date: Date) throws -> NutritionTargets? {
        let versions = try targetVersions()
        let dayStart = calendar.startOfDay(for: date)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return versions.last }
        return versions.last { $0.effectiveFrom < dayEnd } ?? versions.first
    }

    /// The version starting on `date`'s day, updated, or a new one starting
    /// that day. Editing targets twice in a day keeps one version.
    func stageTargets(_ targets: MacroTargets, on date: Date) throws -> NutritionTargets {
        let dayStart = calendar.startOfDay(for: date)
        if let sameDay = try targetVersions().last(where: { calendar.startOfDay(for: $0.effectiveFrom) == dayStart }) {
            sameDay.kcal = targets.kcal
            sameDay.proteinG = targets.proteinG
            sameDay.fatG = targets.fatG
            return sameDay
        }
        let version = NutritionTargets(effectiveFrom: dayStart, kcal: targets.kcal, proteinG: targets.proteinG, fatG: targets.fatG)
        context.insert(version)
        return version
    }
}

extension SavedFood {
    var macros: Macros {
        Macros(kcal: kcal, proteinG: proteinG, fatG: fatG)
    }

    var usage: FoodUsage {
        FoodUsage(name: name, lastUsedAt: lastUsedAt, useCount: useCount)
    }
}

extension FoodEntry {
    var macros: Macros {
        Macros(kcal: kcal, proteinG: proteinG, fatG: fatG)
    }

    var displayName: String {
        FoodEntryRules.displayName(name)
    }
}
