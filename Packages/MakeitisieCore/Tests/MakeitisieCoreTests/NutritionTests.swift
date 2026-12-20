import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Nutrition")
struct NutritionTests {
    private let english = Locale(identifier: "en_US")
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    // MARK: Budget

    @Test("What's left: calories and fat are caps, protein is a goal to reach")
    func budgetUnder() {
        let budget = MacroBudget(
            targets: MacroTargets(kcal: 2_100, proteinG: 150, fatG: 60),
            eaten: Macros(kcal: 860, proteinG: 65.4, fatG: 38.2)
        )
        #expect(budget.kcalLeft == 1_240)
        #expect(budget.caloriesLine(locale: english) == "1,240 kcal left")
        #expect(budget.proteinToGo == 85)
        #expect(budget.proteinLine(locale: english) == "85 g protein to go")
        #expect(budget.fatLine(locale: english) == "22 g fat left")
        #expect(abs(budget.kcalProgress - 860.0 / 2_100) < 1e-9)
        #expect(!budget.isOverCalories && !budget.isProteinGoalHit && !budget.isOverFat)
    }

    @Test("Over the caps and past the protein goal")
    func budgetOver() {
        let budget = MacroBudget(
            targets: MacroTargets(kcal: 2_100, proteinG: 150, fatG: 60),
            eaten: Macros(kcal: 2_220, proteinG: 149.6, fatG: 65)
        )
        #expect(budget.caloriesLine(locale: english) == "120 kcal over")
        #expect(budget.isProteinGoalHit)
        #expect(budget.proteinLine(locale: english) == "Protein goal hit")
        #expect(budget.fatLine(locale: english) == "5 g fat over")
        #expect(budget.kcalProgress == 1)
        #expect(budget.fatProgress == 1)

        let zeroTargets = MacroBudget(targets: MacroTargets(kcal: 2_000, proteinG: 0, fatG: 0), eaten: .zero)
        #expect(zeroTargets.proteinProgress == 0)
        #expect(zeroTargets.isProteinGoalHit)
    }

    @Test("Macros add up and read as one line")
    func macros() {
        let total = Macros(kcal: 320, proteinG: 30, fatG: 2.5) + Macros(kcal: 100, proteinG: 0, fatG: 12)
        #expect(total == Macros(kcal: 420, proteinG: 30, fatG: 14.5))
        #expect(Macros(kcal: 1_320, proteinG: 30, fatG: 2.5).summary(locale: english) == "1,320 kcal · 30 g P · 2.5 g F")
        #expect(MacroTargets(kcal: 100, proteinG: 500, fatG: -5).clamped == MacroTargets(kcal: 800, proteinG: 400, fatG: 0))
    }

    // MARK: Food entries

    @Test("A food needs a value inside the limits; the name is optional and tidied")
    func validation() throws {
        let draft = try FoodDraft(name: "  Greek   yogurt ", macros: Macros(kcal: 150, proteinG: 15, fatG: 4)).validated()
        #expect(draft.name == "Greek yogurt")
        #expect(try FoodDraft(name: "", macros: Macros(kcal: 0, proteinG: 25, fatG: 0)).validated().name == "")

        #expect(throws: FoodEntryError.nothingToLog) {
            try FoodDraft(name: "Water", macros: .zero).validated()
        }
        #expect(throws: FoodEntryError.kcalOutOfRange(FoodEntryRules.kcalRange)) {
            try FoodDraft(name: "", macros: Macros(kcal: 5_001, proteinG: 0, fatG: 0)).validated()
        }
        #expect(throws: FoodEntryError.gramsOutOfRange(FoodEntryRules.gramsRange)) {
            try FoodDraft(name: "", macros: Macros(kcal: 100, proteinG: -1, fatG: 0)).validated()
        }
        #expect(throws: FoodEntryError.gramsOutOfRange(FoodEntryRules.gramsRange)) {
            try FoodDraft(name: "", macros: Macros(kcal: 100, proteinG: 0, fatG: .nan)).validated()
        }
        #expect(throws: FoodEntryError.nameTooLong(60)) {
            try FoodDraft(name: String(repeating: "a", count: 61), macros: Macros(kcal: 100, proteinG: 0, fatG: 0)).validated()
        }
        #expect(FoodDraft(name: "Water", macros: .zero).validationError == .nothingToLog)
        #expect(FoodDraft(name: "Eggs", macros: Macros(kcal: 140, proteinG: 12, fatG: 10)).validationError == nil)
        #expect(FoodEntryRules.displayName("  ") == "Quick add")
        #expect(FoodEntryRules.nameKey("Greek  Yogurt") == FoodEntryRules.nameKey("greek yogurt"))
    }

    @Test("Number fields accept a dot or a comma and nothing else")
    func numberParsing() {
        #expect(FoodEntryRules.number(from: "12,5") == 12.5)
        #expect(FoodEntryRules.number(from: " 7 ") == 7)
        #expect(FoodEntryRules.number(from: "") == 0)
        #expect(FoodEntryRules.number(from: "12.5.1") == nil)
        #expect(FoodEntryRules.number(from: "-3") == nil)
        #expect(FoodEntryRules.number(from: "1e3") == nil)
        #expect(FoodEntryRules.number(from: "abc") == nil)
    }

    @Test("Typed fields become macros: empty is 0, kcal rounds, huge values stay out of range")
    func typedMacros() {
        #expect(FoodEntryRules.macros(kcal: "320.4", protein: "30", fat: "") == Macros(kcal: 320, proteinG: 30, fatG: 0))
        #expect(FoodEntryRules.macros(kcal: "", protein: "2,5", fat: "1") == Macros(kcal: 0, proteinG: 2.5, fatG: 1))
        #expect(FoodEntryRules.macros(kcal: "12a", protein: "", fat: "") == nil)
        let huge = FoodEntryRules.macros(kcal: "99999999999999999999999", protein: "", fat: "")
        #expect(huge?.kcal == FoodEntryRules.kcalRange.upperBound + 1)
        #expect(huge.map { FoodDraft(name: "", macros: $0).validationError } == .kcalOutOfRange(FoodEntryRules.kcalRange))
    }

    @Test("Protein and fat with clearly more calories than entered flag a likely typo")
    func calorieHint() {
        #expect(FoodEntryRules.macrosExceedCalories(Macros(kcal: 100, proteinG: 30, fatG: 10)))
        #expect(!FoodEntryRules.macrosExceedCalories(Macros(kcal: 320, proteinG: 30, fatG: 12)))
        // Label rounding: 25 g protein + 0.5 g fat in a "100 kcal" item.
        #expect(!FoodEntryRules.macrosExceedCalories(Macros(kcal: 100, proteinG: 25, fatG: 0.5)))
    }

    @Test("Food added to today is logged now; to an earlier day, at midday")
    func loggedAt() {
        let now = date(10, 18, 30)
        #expect(FoodEntryRules.loggedAt(on: date(10, 2), now: now, calendar: utc) == now)
        #expect(FoodEntryRules.loggedAt(on: date(8, 23), now: now, calendar: utc) == date(8, 12))
    }

    @Test("Recent foods: last used first, then most used, then by name")
    func ranking() {
        let foods = [
            FoodUsage(name: "Rice", lastUsedAt: nil, useCount: 9),
            FoodUsage(name: "Eggs", lastUsedAt: date(9, 8), useCount: 1),
            FoodUsage(name: "Whey", lastUsedAt: date(10, 7), useCount: 3),
            FoodUsage(name: "Apple", lastUsedAt: nil, useCount: 9),
            FoodUsage(name: "Oats", lastUsedAt: nil, useCount: 0),
        ]
        #expect(foods.sorted(by: FoodUsage.isRankedBefore).map(\.name) == ["Whey", "Eggs", "Apple", "Rice", "Oats"])
    }

    // MARK: Targets

    @Test("Mifflin-St Jeor × activity minus the deficit; protein per kg; fat as a share")
    func targetsMale() throws {
        let inputs = TargetInputs(
            bodyWeightKg: 100, goalWeightKg: 85, heightCm: 180, age: 35,
            sex: .male, activityLevel: .moderatelyActive
        )
        let suggestion = try #require(TargetCalculator.suggest(inputs))
        #expect(suggestion.bmr == 1_955)
        #expect(suggestion.maintenanceKcal == 3_030)
        #expect(suggestion.targets == MacroTargets(kcal: 2_530, proteinG: 200, fatG: 70))
        #expect(suggestion.warnings.isEmpty)
        // BMI 30.9 suggests goal weight; 27.8 keeps body weight.
        #expect(TargetCalculator.suggestedProteinBasis(weightKg: 100, heightCm: 180, goalWeightKg: 85) == .goalWeight)
        #expect(TargetCalculator.suggestedProteinBasis(weightKg: 90, heightCm: 180, goalWeightKg: 85) == .bodyWeight)
    }

    @Test("A large deficit warns under the floor and fat never goes under 0.6 g/kg")
    func targetsFemale() throws {
        var inputs = TargetInputs(
            bodyWeightKg: 70, goalWeightKg: nil, heightCm: 165, age: 30,
            sex: .female, activityLevel: .sedentary
        )
        let atFloor = try #require(TargetCalculator.suggest(inputs))
        #expect(atFloor.targets.kcal == 1_200)
        #expect(!atFloor.warnings.contains(.belowMinimum(kcal: 1_200)))

        inputs.deficitKcal = 600
        let under = try #require(TargetCalculator.suggest(inputs))
        #expect(under.targets == MacroTargets(kcal: 1_100, proteinG: 140, fatG: 42))
        #expect(under.warnings == [.belowMinimum(kcal: 1_200), .fatRaisedToMinimum(grams: 42)])
    }

    @Test("Very overweight: protein from goal weight; macros above calories are flagged")
    func targetsEdgeCases() throws {
        #expect(TargetCalculator.suggestedProteinBasis(weightKg: 140, heightCm: 175, goalWeightKg: 90) == .goalWeight)
        #expect(TargetCalculator.suggestedProteinBasis(weightKg: 140, heightCm: 175, goalWeightKg: nil) == .bodyWeight)
        let heavy = TargetInputs(
            bodyWeightKg: 140, goalWeightKg: 90, heightCm: 175, age: 40,
            sex: .male, activityLevel: .lightlyActive, proteinBasis: .goalWeight
        )
        #expect(try #require(TargetCalculator.suggest(heavy)).targets.proteinG == 180)

        let tiny = TargetInputs(
            bodyWeightKg: 45, goalWeightKg: nil, heightCm: 150, age: 60,
            sex: .female, activityLevel: .sedentary, deficitKcal: 1_000, proteinPerKg: 2.4
        )
        let suggestion = try #require(TargetCalculator.suggest(tiny))
        #expect(suggestion.warnings == [.belowMinimum(kcal: 1_200), .fatRaisedToMinimum(grams: 27), .macrosExceedCalories])

        var invalid = heavy
        invalid.age = 10
        #expect(TargetCalculator.suggest(invalid) == nil)
        invalid.age = 40
        invalid.proteinPerKg = 3
        #expect(TargetCalculator.suggest(invalid) == nil)
    }

    // MARK: Protein reminder

    @Test("Today's reminder only when protein is short and the time is ahead; tomorrow's with the full target")
    func proteinReminder() {
        let both = ProteinReminder.reminders(
            minuteOfDay: 20 * 60, now: date(10, 15), proteinToGoToday: 45, proteinTargetTomorrow: 150, calendar: utc
        )
        #expect(both == [
            ProteinReminder(kind: .today, fireDate: date(10, 20), grams: 45),
            ProteinReminder(kind: .tomorrow, fireDate: date(11, 20), grams: 150),
        ])
        #expect(both[0].body == "You still need 45 g protein today.")

        let late = ProteinReminder.reminders(
            minuteOfDay: 20 * 60, now: date(10, 21), proteinToGoToday: 45, proteinTargetTomorrow: 150, calendar: utc
        )
        #expect(late.map(\.kind) == [.tomorrow])

        let hit = ProteinReminder.reminders(
            minuteOfDay: 19 * 60 + 30, now: date(10, 15), proteinToGoToday: 0, proteinTargetTomorrow: 150, calendar: utc
        )
        #expect(hit == [ProteinReminder(kind: .tomorrow, fireDate: date(11, 19, 30), grams: 150)])

        #expect(ProteinReminder.reminders(
            minuteOfDay: 20 * 60, now: date(10, 15), proteinToGoToday: nil, proteinTargetTomorrow: nil, calendar: utc
        ).isEmpty)
    }

    @Test("Reminders keep their wall-clock time across a daylight-saving change")
    func reminderDaylightSaving() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let now = try #require(newYork.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 10)))
        let reminders = ProteinReminder.reminders(
            minuteOfDay: 20 * 60, now: now, proteinToGoToday: 10, proteinTargetTomorrow: 150, calendar: newYork
        )
        #expect(reminders.map { newYork.component(.hour, from: $0.fireDate) } == [20, 20])
    }
}
