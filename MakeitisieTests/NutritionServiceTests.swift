import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Food logging, saved foods, targets and the protein reminder's inputs
/// against an in-memory store.
@MainActor
@Suite("Nutrition service")
struct NutritionServiceTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let calendar = Calendar.current
    /// A day in the past, so weigh-ins (checked against the real clock) are
    /// allowed.
    private let t0 = Date(timeIntervalSinceReferenceDate: 788_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "NutritionServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults, calendar: calendar)
        try services.seedIfNeeded()
        let settings = try services.settings.current()
        settings.createdAt = try day(-2)
        try services.settings.save()
    }

    private var nutrition: NutritionService { services.nutrition }

    /// `offset` days from `t0`'s day, at `hour`.
    private func day(_ offset: Int, hour: Int = 12) throws -> Date {
        let start = try #require(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: t0)))
        return try #require(calendar.date(byAdding: .hour, value: hour, to: start))
    }

    private func draft(_ name: String, kcal: Int, protein: Double, fat: Double) -> FoodDraft {
        FoodDraft(name: name, macros: Macros(kcal: kcal, proteinG: protein, fatG: fat))
    }

    // MARK: - Logging

    @Test("Logging validates, refuses future days and puts earlier days' food at midday")
    func logging() throws {
        let now = try day(0, hour: 9)
        let breakfast = try nutrition.log(draft("Oats", kcal: 350, protein: 12, fat: 7), on: now, saveAsFood: false, now: now)
        #expect(breakfast.loggedAt == now)

        let backfilled = try nutrition.log(draft("", kcal: 500, protein: 40, fat: 20), on: day(-1, hour: 22), saveAsFood: false, now: now)
        #expect(try backfilled.loggedAt == day(-1, hour: 12))
        #expect(backfilled.displayName == FoodEntryRules.unnamedTitle)

        #expect(throws: NutritionError.futureDay) {
            try nutrition.log(draft("Pizza", kcal: 900, protein: 35, fat: 40), on: try day(1), saveAsFood: false, now: now)
        }
        #expect(throws: FoodEntryError.nothingToLog) {
            try nutrition.log(draft("Water", kcal: 0, protein: 0, fat: 0), on: now, saveAsFood: true, now: now)
        }

        let today = try nutrition.day(now)
        #expect(today.entries.count == 1)
        #expect(today.eaten == Macros(kcal: 350, proteinG: 12, fatG: 7))
        #expect(today.targets == nil)
        #expect(today.budget == nil)
        #expect(try nutrition.recentFoods().isEmpty)
    }

    @Test("A food saved again by name takes the new values; entries keep the values they were logged with")
    func savedFoodUpsert() throws {
        let now = try day(0, hour: 8)
        let first = try nutrition.log(draft("Greek yogurt", kcal: 150, protein: 15, fat: 4), on: now, saveAsFood: true, now: now)
        let second = try nutrition.log(
            draft("  greek   YOGURT ", kcal: 160, protein: 16, fat: 4),
            on: now,
            saveAsFood: true,
            now: now.addingTimeInterval(60)
        )

        let foods = try nutrition.recentFoods()
        #expect(foods.count == 1)
        let yogurt = try #require(foods.first)
        #expect(yogurt.name == "greek YOGURT")
        #expect(yogurt.kcal == 160)
        #expect(yogurt.useCount == 2)
        #expect(first.savedFood === yogurt)
        #expect(second.savedFood === yogurt)
        #expect(first.kcal == 150)

        let readded = try nutrition.add(yogurt, on: now, now: now.addingTimeInterval(120))
        #expect(readded.macros == yogurt.macros)
        #expect(yogurt.useCount == 3)

        // Changing the saved food later leaves the re-added entry alone.
        try nutrition.log(draft("Greek yogurt", kcal: 200, protein: 20, fat: 5), on: now, saveAsFood: true, now: now.addingTimeInterval(180))
        #expect(readded.kcal == 160)
        #expect(yogurt.kcal == 200)
    }

    @Test("Recent foods: last used first")
    func recentOrder() throws {
        let now = try day(0, hour: 8)
        try nutrition.log(draft("Eggs", kcal: 140, protein: 12, fat: 10), on: now, saveAsFood: true, now: now)
        try nutrition.log(draft("Whey", kcal: 120, protein: 24, fat: 2), on: now, saveAsFood: true, now: now.addingTimeInterval(60))
        #expect(try nutrition.recentFoods().map(\.name) == ["Whey", "Eggs"])

        let eggs = try #require(try nutrition.recentFoods().last)
        try nutrition.add(eggs, on: now, now: now.addingTimeInterval(120))
        #expect(try nutrition.recentFoods().map(\.name) == ["Eggs", "Whey"])
        #expect(try nutrition.recentFoods(limit: 1).map(\.name) == ["Eggs"])
    }

    @Test("Deleting an entry counts one use fewer; removing a saved food keeps its entries")
    func deleting() throws {
        let now = try day(0, hour: 8)
        let first = try nutrition.log(draft("Rice", kcal: 260, protein: 5, fat: 1), on: now, saveAsFood: true, now: now)
        let rice = try #require(first.savedFood)
        try nutrition.add(rice, on: now, now: now.addingTimeInterval(60))
        #expect(rice.useCount == 2)

        try nutrition.delete(first)
        #expect(rice.useCount == 1)
        #expect(try nutrition.day(now).entries.count == 1)

        try nutrition.delete(rice)
        #expect(try nutrition.recentFoods().isEmpty)
        let remaining = try #require(try nutrition.day(now).entries.first)
        #expect(remaining.kcal == 260)
        #expect(remaining.savedFood == nil)
    }

    // MARK: - Targets

    @Test("Targets: a same-day edit replaces that day's; earlier days keep theirs")
    func targetVersions() throws {
        let first = MacroTargets(kcal: 2_100, proteinG: 160, fatG: 70)
        try nutrition.saveManualTargets(MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60), now: day(-3, hour: 9))
        try nutrition.saveManualTargets(first, now: day(-3, hour: 18))

        let second = MacroTargets(kcal: 1_900, proteinG: 170, fatG: 60)
        try nutrition.saveManualTargets(second, now: day(0, hour: 7))

        #expect(try nutrition.targets(on: day(-3)) == first)
        #expect(try nutrition.targets(on: day(-1)) == first)
        #expect(try nutrition.targets(on: day(0, hour: 1)) == second)
        #expect(try nutrition.targets(on: day(5)) == second)
        // Before any targets existed, the first ones apply.
        #expect(try nutrition.targets(on: day(-30)) == first)

        try nutrition.log(draft("Steak", kcal: 600, protein: 55, fat: 40), on: day(0), saveAsFood: false, now: day(0, hour: 13))
        let budget = try #require(try nutrition.day(day(0)).budget)
        #expect(budget.kcalLeft == 1_300)
        #expect(budget.proteinToGo == 115)
        #expect(budget.fatLeft == 20)
    }

    @Test("Manual targets are clamped to their ranges")
    func manualClamp() throws {
        try nutrition.saveManualTargets(MacroTargets(kcal: 100, proteinG: 900, fatG: -5), now: day(0))
        #expect(try nutrition.targets(on: day(0)) == MacroTargets(kcal: 800, proteinG: 400, fatG: 0))
    }

    @Test("Suggested targets keep their inputs and fill the profile; manual targets drop the inputs")
    func suggestedTargets() throws {
        let inputs = TargetInputs(
            bodyWeightKg: 90,
            goalWeightKg: nil,
            heightCm: 180,
            age: 35,
            sex: .male,
            activityLevel: .moderatelyActive
        )
        let suggestion = try #require(TargetCalculator.suggest(inputs))
        try nutrition.saveSuggestedTargets(suggestion, inputs: inputs, now: day(0))

        let setup = try nutrition.targetsSetup(now: day(0))
        #expect(setup.hasTargets)
        #expect(!setup.isManual)
        #expect(setup.targets == suggestion.targets)
        #expect(setup.inputs == inputs)

        let profile = try services.settings.current()
        #expect(profile.heightCm == 180)
        #expect(profile.sex == .male)
        #expect(profile.birthYear == calendar.component(.year, from: try day(0)) - 35)

        try nutrition.saveManualTargets(MacroTargets(kcal: 2_400, proteinG: 180, fatG: 70), now: day(0, hour: 20))
        let manual = try nutrition.targetsSetup(now: day(0, hour: 21))
        #expect(manual.isManual)
        #expect(manual.targets == MacroTargets(kcal: 2_400, proteinG: 180, fatG: 70))
        // The helper falls back to the profile.
        #expect(manual.inputs.heightCm == 180)
        #expect(manual.inputs.goalWeightKg == nil)

        var invalid = inputs
        invalid.heightCm = 20
        #expect(throws: NutritionError.invalidInputs) {
            try nutrition.saveSuggestedTargets(suggestion, inputs: invalid, now: try day(0))
        }
    }

    @Test("Goal-weight protein is recognised when the stored targets are read back")
    func goalWeightBasis() throws {
        let inputs = TargetInputs(
            bodyWeightKg: 120,
            goalWeightKg: 90,
            heightCm: 175,
            age: 40,
            sex: .female,
            activityLevel: .lightlyActive,
            proteinBasis: .goalWeight
        )
        let suggestion = try #require(TargetCalculator.suggest(inputs))
        #expect(suggestion.targets.proteinG == 180)
        try nutrition.saveSuggestedTargets(suggestion, inputs: inputs, now: day(0))
        #expect(try nutrition.targetsSetup(now: day(0)).inputs.proteinBasis == .goalWeight)
    }

    @Test("The calculator starts from the latest weigh-in, then defaults")
    func defaultInputs() throws {
        let fresh = try nutrition.targetsSetup(now: day(0))
        #expect(!fresh.hasTargets)
        #expect(fresh.targets == .starting)
        #expect(fresh.inputs.bodyWeightKg == BodyWeightRules.defaultKilograms)
        #expect(fresh.inputs.heightCm == NutritionService.defaultHeightCm)
        #expect(fresh.inputs.age == NutritionService.defaultAge)

        try services.bodyWeight.log(kilograms: 84.2, on: day(-1))
        #expect(try nutrition.targetsSetup(now: day(0)).inputs.bodyWeightKg == 84.2)
    }

    // MARK: - Protein reminder

    @Test("Reminder: today's while protein is short and the time is ahead; tomorrow's with the full target; none when off")
    func proteinReminder() throws {
        let settings = try services.settings.current()
        settings.proteinReminderEnabled = true
        settings.proteinReminderMinuteOfDay = 20 * 60
        try services.settings.save()
        try nutrition.saveManualTargets(MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60), now: day(0, hour: 7))
        try nutrition.log(draft("Chicken", kcal: 300, protein: 50, fat: 6), on: day(0), saveAsFood: false, now: day(0, hour: 9))

        let scheduler = services.proteinReminder
        let noon = try scheduler.currentReminders(now: day(0, hour: 12))
        #expect(noon.first { $0.kind == .today }?.grams == 100)
        #expect(noon.first { $0.kind == .tomorrow }?.grams == 150)
        #expect(try noon.first { $0.kind == .today }?.fireDate == day(0, hour: 20))

        try nutrition.log(draft("Whey", kcal: 500, protein: 100, fat: 5), on: day(0), saveAsFood: false, now: day(0, hour: 13))
        #expect(try scheduler.currentReminders(now: day(0, hour: 14)).map(\.kind) == [.tomorrow])
        // Past the time, today's is gone.
        #expect(try scheduler.currentReminders(now: day(0, hour: 21)).map(\.kind) == [.tomorrow])

        settings.proteinReminderEnabled = false
        try services.settings.save()
        #expect(try scheduler.currentReminders(now: day(0, hour: 12)).isEmpty)
    }

    @Test("Reminder: nothing to remind about without targets")
    func reminderWithoutTargets() throws {
        let settings = try services.settings.current()
        settings.proteinReminderEnabled = true
        try services.settings.save()
        #expect(try services.proteinReminder.currentReminders(now: day(0, hour: 12)).isEmpty)
    }

    // MARK: - View models

    @Test("Tab: the day switcher stops at the first day and today; a one-tap add can be undone")
    func tabViewModel() throws {
        let now = try day(0, hour: 10)
        let food = try nutrition.log(draft("Banana", kcal: 105, protein: 1.3, fat: 0.4), on: now, saveAsFood: true, now: now)
        let banana = try #require(food.savedFood)

        let viewModel = NutritionTabViewModel(nutrition: nutrition, calendar: calendar, now: now)
        viewModel.load(now: now)
        #expect(viewModel.isToday)
        #expect(viewModel.dayTitle == "Today")
        #expect(!viewModel.canShowNextDay)
        #expect(viewModel.canShowPreviousDay)
        #expect(viewModel.recentFoods.map(\.name) == ["Banana"])

        viewModel.showPreviousDay()
        #expect(viewModel.dayTitle == "Yesterday")
        viewModel.showPreviousDay()
        #expect(!viewModel.canShowPreviousDay)
        let firstDay = viewModel.selectedDay
        viewModel.showPreviousDay()
        #expect(viewModel.selectedDay == firstDay)

        viewModel.add(banana)
        #expect(viewModel.day?.entries.count == 1)
        #expect(viewModel.loggedCount == 1)
        let notice = try #require(viewModel.undoNotice)
        #expect(notice.foodName == "Banana")
        #expect(viewModel.deletedCount == 0)
        viewModel.undo(notice)
        #expect(viewModel.undoNotice == nil)
        #expect(viewModel.day?.entries.isEmpty == true)
        #expect(viewModel.deletedCount == 1)
        viewModel.undo(notice)
        #expect(viewModel.deletedCount == 1)

        viewModel.showToday()
        #expect(viewModel.isToday)
        #expect(viewModel.day?.entries.count == 1)
    }

    @Test("Quick add: numbers only, and saved to My foods only with a name")
    func quickAdd() throws {
        let now = try day(0, hour: 13)
        let unnamed = QuickAddViewModel(nutrition: nutrition, day: now, now: now, calendar: calendar)
        #expect(unnamed.dayNote == nil)
        #expect(!unnamed.canAdd)
        #expect(unnamed.problem == nil)

        unnamed.kcalText = "3a0"
        #expect(!unnamed.canAdd)
        #expect(unnamed.problem != nil)

        unnamed.kcalText = "320"
        unnamed.proteinText = "30"
        unnamed.fatText = "12,5"
        #expect(unnamed.canAdd)
        #expect(unnamed.problem == nil)
        #expect(!unnamed.showsCalorieHint)
        #expect(unnamed.add(now: now))
        #expect(try nutrition.recentFoods().isEmpty)

        let named = QuickAddViewModel(nutrition: nutrition, day: try day(-1), now: now, calendar: calendar)
        #expect(named.dayNote != nil)
        named.name = "Chicken wrap"
        named.kcalText = "100"
        named.proteinText = "40"
        named.fatText = "10"
        #expect(named.showsCalorieHint)
        #expect(named.add(now: now))
        #expect(try nutrition.recentFoods().map(\.name) == ["Chicken wrap"])
        #expect(try nutrition.day(day(-1)).eaten.kcal == 100)
        #expect(try nutrition.day(now).eaten == Macros(kcal: 320, proteinG: 30, fatG: 12.5))
    }

    @Test("Targets screen: steppers snap and stay in range; the calculator's targets save")
    func targetsViewModel() throws {
        #expect(TargetsViewModel.snapped(2_030, step: 50, direction: 1, range: 800...6_000) == 2_050)
        #expect(TargetsViewModel.snapped(2_030, step: 50, direction: -1, range: 800...6_000) == 2_000)
        #expect(TargetsViewModel.snapped(2_000, step: 50, direction: -1, range: 800...6_000) == 1_950)
        #expect(TargetsViewModel.snapped(800, step: 50, direction: -1, range: 800...6_000) == 800)
        #expect(TargetsViewModel.feetAndInches(180) == "5′ 11″")

        let viewModel = TargetsViewModel(nutrition: nutrition, settings: services.settings)
        viewModel.loadIfNeeded(now: try day(0))
        #expect(viewModel.mode == .calculator)
        #expect(!viewModel.hasTargets)

        viewModel.step(.deficit, by: 1)
        #expect(viewModel.inputs.deficitKcal == 550)
        for _ in 0..<10 {
            viewModel.step(.proteinPerKg, by: 1)
        }
        #expect(viewModel.inputs.proteinPerKg == 2.4)
        #expect(!viewModel.canStep(.proteinPerKg, by: 1))
        #expect(!viewModel.canStep(.goalWeight, by: 1))

        viewModel.usesGoalWeight = true
        #expect(viewModel.inputs.goalWeightKg == 72)
        viewModel.usesGoalWeight = false
        #expect(viewModel.inputs.goalWeightKg == nil)
        #expect(viewModel.inputs.proteinBasis == .bodyWeight)

        let suggestion = try #require(viewModel.suggestion)
        #expect(viewModel.save(now: try day(0)))
        #expect(viewModel.savedCount == 1)
        #expect(try nutrition.targets(on: day(0)) == suggestion.targets)

        viewModel.selectedMode = .manual
        viewModel.step(.kcal, by: 1)
        #expect(viewModel.manualText(.kcal) == 2_050.formatted())
        #expect(viewModel.save(now: try day(0, hour: 18)))
        #expect(try nutrition.targetsSetup(now: day(0, hour: 19)).isManual)
    }
}
