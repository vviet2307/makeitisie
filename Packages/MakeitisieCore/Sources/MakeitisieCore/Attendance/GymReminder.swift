import Foundation

/// "Gym day" on the planned weekdays.
///
/// Notification text is fixed when it is scheduled, so the app reschedules
/// the next two weeks whenever it opens or closes. Only the first reminder
/// names the workout: the program moves on after each one, so later days
/// aren't known yet.
public struct GymReminder: Equatable, Sendable {
    /// Two weeks, so reminders keep coming when the app isn't opened, which
    /// is when they matter most.
    public static let horizonDays = 14
    /// Default reminder time: 17:00.
    public static let defaultMinuteOfDay = 17 * 60

    public var identifier: String
    public var fireDate: Date
    /// "Upper A"; only on the first reminder.
    public var workoutName: String?

    public init(identifier: String, fireDate: Date, workoutName: String?) {
        self.identifier = identifier
        self.fireDate = fireDate
        self.workoutName = workoutName
    }

    public var title: String { "Gym day" }

    public var body: String {
        workoutName.map { "\($0) is up next." } ?? "You planned to train today."
    }

    /// Every identifier a reminder can have, to clear pending ones.
    public static let allIdentifiers = (0..<horizonDays).map(identifier(forDayOffset:))

    /// - Parameters:
    ///   - minuteOfDay: Reminder time, minutes after midnight.
    ///   - plannedWeekdays: `Calendar` weekday numbers (1 = Sunday).
    ///   - settledDays: Days already trained or marked as rest: no reminder.
    ///   - nextWorkout: The program's next day.
    public static func reminders(
        minuteOfDay: Int,
        plannedWeekdays: Set<Int>,
        settledDays: Set<Date>,
        nextWorkout: String?,
        now: Date,
        calendar: Calendar = .current
    ) -> [GymReminder] {
        let today = calendar.startOfDay(for: now)
        let settled = Set(settledDays.map { calendar.startOfDay(for: $0) })
        var reminders: [GymReminder] = []
        for offset in 0..<horizonDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  plannedWeekdays.contains(calendar.component(.weekday, from: day)),
                  !settled.contains(day),
                  let fireDate = calendar.wallClock(on: day, minuteOfDay: minuteOfDay),
                  fireDate > now else { continue }
            reminders.append(GymReminder(
                identifier: identifier(forDayOffset: offset),
                fireDate: fireDate,
                workoutName: reminders.isEmpty ? nextWorkout.flatMap { $0.isEmpty ? nil : $0 } : nil
            ))
        }
        return reminders
    }

    private static func identifier(forDayOffset offset: Int) -> String {
        "gym-reminder.\(offset)"
    }
}
