import Foundation
import MakeitisieCore
import Observation

/// "Added Greek yogurt · Undo": shown for a few seconds after a one-tap add.
struct FoodUndoNotice: Identifiable, Equatable {
    let id = UUID()
    let entry: FoodEntry
    let foodName: String

    static func == (lhs: FoodUndoNotice, rhs: FoodUndoNotice) -> Bool {
        lhs.id == rhs.id
    }
}

/// The Nutrition tab: one day's food against its targets, saved foods for
/// one-tap re-adding and a day switcher that never goes past today.
@MainActor
@Observable
final class NutritionTabViewModel {
    private(set) var day: NutritionDay?
    /// Start of the day on screen.
    private(set) var selectedDay: Date
    /// Saved foods, last used first.
    private(set) var recentFoods: [SavedFood] = []
    private(set) var canShowPreviousDay = false
    private(set) var canShowNextDay = false
    private(set) var undoNotice: FoodUndoNotice?
    /// Bumped after each logged food, for a success haptic.
    private(set) var loggedCount = 0
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var errorAlert = ErrorAlert()

    /// Start of the earliest day the switcher reaches.
    private var firstDay: Date
    /// Start of today, as of the last load.
    private var today: Date

    private let nutrition: NutritionService
    private let calendar: Calendar

    init(nutrition: NutritionService, calendar: Calendar = .current, now: Date = .now) {
        self.nutrition = nutrition
        self.calendar = calendar
        let today = calendar.startOfDay(for: now)
        self.today = today
        self.firstDay = today
        self.selectedDay = today
    }

    var isToday: Bool { selectedDay == today }

    /// "Today", "Yesterday" or "Fri 18 Dec".
    var dayTitle: String {
        NutritionFormat.dayTitle(selectedDay, today: today, calendar: calendar)
    }

    /// Reloads the day on screen. When it showed today and the date has
    /// changed since, it moves on to the new today.
    func load(now: Date = .now) {
        let newToday = calendar.startOfDay(for: now)
        if selectedDay == today || selectedDay > newToday {
            selectedDay = newToday
        }
        today = newToday
        do {
            firstDay = min(try nutrition.firstDay(), today)
            selectedDay = max(selectedDay, firstDay)
            reload()
        } catch {
            errorAlert.show(error)
        }
    }

    func showPreviousDay() {
        move(byDays: -1)
    }

    func showNextDay() {
        move(byDays: 1)
    }

    func showToday() {
        select(today)
    }

    /// One-tap add of a saved food to the day on screen, with an undo toast.
    func add(_ food: SavedFood) {
        do {
            let entry = try nutrition.add(food, on: selectedDay)
            undoNotice = FoodUndoNotice(entry: entry, foodName: entry.displayName)
            loggedCount += 1
            reload()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Removes the entry the toast was shown for.
    func undo(_ notice: FoodUndoNotice) {
        guard undoNotice == notice else { return }
        delete(notice.entry)
    }

    func clearUndoNotice(_ notice: FoodUndoNotice) {
        if undoNotice == notice {
            undoNotice = nil
        }
    }

    func delete(_ entry: FoodEntry) {
        if undoNotice?.entry === entry {
            undoNotice = nil
        }
        do {
            try nutrition.delete(entry)
            deletedCount += 1
            reload()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Takes a food off the saved list; entries logged from it keep their
    /// values.
    func removeFromSavedFoods(_ food: SavedFood) {
        do {
            try nutrition.delete(food)
            deletedCount += 1
            reload()
        } catch {
            errorAlert.show(error)
        }
    }

    /// After quick add logged a food.
    func foodLogged() {
        loggedCount += 1
        reload()
    }

    // MARK: - Helpers

    private func move(byDays days: Int) {
        guard let date = calendar.date(byAdding: .day, value: days, to: selectedDay) else { return }
        select(date)
    }

    private func select(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        guard day >= firstDay, day <= today, day != selectedDay else { return }
        selectedDay = day
        // The toast names a food added to the day that was on screen.
        undoNotice = nil
        reload()
    }

    private func reload() {
        do {
            day = try nutrition.day(selectedDay)
            recentFoods = try nutrition.recentFoods()
        } catch {
            errorAlert.show(error)
        }
        canShowPreviousDay = selectedDay > firstDay
        canShowNextDay = selectedDay < today
    }
}

/// Nutrition numbers and dates for display.
enum NutritionFormat {
    /// "1,320 kcal"
    static func kcal(_ value: Int) -> String {
        "\(value.formatted()) kcal"
    }

    /// "30 g", "2.5 g"
    static func grams(_ value: Double) -> String {
        "\(Macros.grams(value)) g"
    }

    /// "30 g P · 12 g F"
    static func proteinAndFat(_ macros: Macros) -> String {
        "\(grams(macros.proteinG)) P · \(grams(macros.fatG)) F"
    }

    /// "Today", "Yesterday" or "Fri 18 Dec".
    static func dayTitle(_ day: Date, today: Date, calendar: Calendar) -> String {
        if calendar.isDate(day, inSameDayAs: today) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
