import Foundation
import MakeitisieCore
import Observation

/// Quick add: calories, protein and fat from the number pad, an optional
/// name, and whether to keep the food for one-tap re-adding.
@MainActor
@Observable
final class QuickAddViewModel {
    enum Field: Hashable, CaseIterable {
        case kcal
        case protein
        case fat
        case name

        /// The field after this one; `nil` after the last.
        var next: Field? {
            let all = Field.allCases
            guard let index = all.firstIndex(of: self), index + 1 < all.count else { return nil }
            return all[index + 1]
        }
    }

    var kcalText = ""
    var proteinText = ""
    var fatText = ""
    var name = ""
    /// Keeps the food in "My foods". Only applies once there is a name.
    var saveAsFood = true
    var errorAlert = ErrorAlert()

    /// The day the food is logged on.
    let day: Date
    /// "Logging for Fri 18 Dec" for an earlier day; `nil` for today.
    let dayNote: String?

    private let nutrition: NutritionService

    init(nutrition: NutritionService, day: Date, now: Date = .now, calendar: Calendar = .current) {
        self.nutrition = nutrition
        self.day = day
        self.dayNote = calendar.isDate(day, inSameDayAs: now)
            ? nil
            : "Logging for \(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))"
    }

    /// The typed values; `nil` while a field isn't a number.
    var macros: Macros? {
        FoodEntryRules.macros(kcal: kcalText, protein: proteinText, fat: fatText)
    }

    var hasName: Bool {
        !FoodEntryRules.normalizedName(name).isEmpty
    }

    var canAdd: Bool {
        guard let macros else { return false }
        return FoodDraft(name: name, macros: macros).validationError == nil
    }

    /// Why Add is off. Nothing while the form is still empty.
    var problem: String? {
        let typed = [kcalText, proteinText, fatText, name].contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard typed else { return nil }
        guard let macros else { return "Use numbers only, with a dot or comma for decimals." }
        return FoodDraft(name: name, macros: macros).validationError?.message
    }

    /// Protein and fat alone have clearly more calories than typed.
    var showsCalorieHint: Bool {
        guard let macros, canAdd else { return false }
        return FoodEntryRules.macrosExceedCalories(macros)
    }

    /// Logs the food. Returns `false` and shows the error when it fails.
    func add(now: Date = .now) -> Bool {
        guard let macros else { return false }
        do {
            try nutrition.log(FoodDraft(name: name, macros: macros), on: day, saveAsFood: saveAsFood && hasName, now: now)
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }
}
