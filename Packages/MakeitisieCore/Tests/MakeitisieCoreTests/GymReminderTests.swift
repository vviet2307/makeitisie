import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Gym reminders, workout end and typed weights")
struct GymReminderTests {
    private func calendar(_ zone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// 2 March 2026 is a Monday.
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    @Test("Reminds on planned weekdays for two weeks; only the first names the workout")
    func plannedDays() {
        let utc = calendar()
        let reminders = GymReminder.reminders(
            minuteOfDay: 17 * 60 + 30, plannedWeekdays: [2, 5], settledDays: [],
            nextWorkout: "Upper A", now: date(2, 9, in: utc), calendar: utc
        )
        #expect(reminders.map(\.fireDate) == [2, 5, 9, 12].map { date($0, 17, 30, in: utc) })
        #expect(reminders.map(\.body) == ["Upper A is up next."] + Array(repeating: "You planned to train today.", count: 3))
        #expect(Set(reminders.map(\.identifier)).isSubset(of: GymReminder.allIdentifiers))
        #expect(Set(reminders.map(\.identifier)).count == 4)
    }

    @Test("Nothing today once it's trained, marked as rest, or the time has passed")
    func settledToday() {
        let utc = calendar()
        func first(settled: Set<Date>, hour: Int) -> GymReminder? {
            GymReminder.reminders(
                minuteOfDay: 17 * 60, plannedWeekdays: [2, 5], settledDays: settled,
                nextWorkout: "Lower A", now: date(2, hour, in: utc), calendar: utc
            ).first
        }
        #expect(first(settled: [date(2, 7, in: utc)], hour: 9)?.fireDate == date(5, 17, in: utc))
        #expect(first(settled: [], hour: 17)?.fireDate == date(5, 17, in: utc))
        // The name moves to whichever reminder comes first.
        #expect(first(settled: [], hour: 18)?.workoutName == "Lower A")
    }

    @Test("No planned days, no reminders; without a program the text stays general")
    func edges() {
        let utc = calendar()
        #expect(GymReminder.reminders(
            minuteOfDay: 600, plannedWeekdays: [], settledDays: [], nextWorkout: "A", now: date(2, 9, in: utc), calendar: utc
        ).isEmpty)
        let unnamed = GymReminder.reminders(
            minuteOfDay: 600, plannedWeekdays: [2], settledDays: [], nextWorkout: "", now: date(2, 9, in: utc), calendar: utc
        )
        #expect(unnamed.first?.body == "You planned to train today.")
    }

    @Test("The reminder keeps its wall-clock time across a daylight-saving change")
    func daylightSaving() {
        // Paris moves its clocks on Sunday 29 March 2026.
        let paris = calendar("Europe/Paris")
        let reminders = GymReminder.reminders(
            minuteOfDay: 17 * 60, plannedWeekdays: Set(1...7), settledDays: [],
            nextWorkout: nil, now: date(27, 9, in: paris), calendar: paris
        )
        #expect(reminders.count == GymReminder.horizonDays)
        #expect(reminders.allSatisfy { paris.component(.hour, from: $0.fireDate) == 17 })
    }

    @Test("A workout left running ends at its last set, from 30 minutes on")
    func forgottenEnd() {
        let last = Date(timeIntervalSinceReferenceDate: 800_000_000)
        #expect(WorkoutEnd.forgottenEnd(lastSetAt: last, now: last.addingTimeInterval(29 * 60)) == nil)
        #expect(WorkoutEnd.forgottenEnd(lastSetAt: last, now: last.addingTimeInterval(30 * 60)) == last)
        #expect(WorkoutEnd.forgottenEnd(lastSetAt: last, now: last.addingTimeInterval(14 * 3_600)) == last)
        #expect(WorkoutEnd.forgottenEnd(lastSetAt: nil, now: last) == nil)
    }

    @Test("Typed weights accept a dot or a comma, in either unit, inside the limits")
    func typedWeights() throws {
        #expect(WeightEntry.kilograms(from: "82.5", unit: .kg) == 82.5)
        #expect(WeightEntry.kilograms(from: " 82,5 ", unit: .kg) == 82.5)
        #expect(WeightEntry.kilograms(from: "0", unit: .kg) == 0)
        #expect(WeightEntry.kilograms(from: "1000", unit: .kg) == 1_000)
        for bad in ["", " ", "1000.5", "-5", "8.2.5", "80kg", ".", "1e3"] {
            #expect(WeightEntry.kilograms(from: bad, unit: .kg) == nil, "\(bad)")
        }
        let pounds = try #require(WeightEntry.kilograms(from: "135", unit: .lb))
        #expect(WeightFormatter.string(fromKilograms: pounds, unit: .lb) == "135 lb")

        let english = Locale(identifier: "en_US")
        #expect(WeightEntry.text(fromKilograms: 62.5, unit: .kg, locale: english) == "62.5")
        #expect(WeightEntry.text(fromKilograms: 0, unit: .kg, locale: english).isEmpty)
    }
}
