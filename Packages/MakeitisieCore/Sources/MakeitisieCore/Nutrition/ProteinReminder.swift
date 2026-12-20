import Foundation

/// The evening "You still need X g protein today" notification.
///
/// Notification text is fixed when it is scheduled, so the app reschedules
/// whenever food, targets or the setting change: today's reminder with what
/// is still needed (none once the goal is hit or the time has passed), and
/// tomorrow's with the full target in case the app isn't opened before then.
public struct ProteinReminder: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case today
        case tomorrow

        public var identifier: String { "protein-reminder.\(rawValue)" }
    }

    public var kind: Kind
    public var fireDate: Date
    public var grams: Int

    public init(kind: Kind, fireDate: Date, grams: Int) {
        self.kind = kind
        self.fireDate = fireDate
        self.grams = grams
    }

    public var title: String { "Protein" }
    public var body: String { "You still need \(grams) g protein today." }

    /// Default reminder time: 20:00.
    public static let defaultMinuteOfDay = 20 * 60

    /// - Parameters:
    ///   - minuteOfDay: Reminder time, minutes after midnight.
    ///   - proteinToGoToday: Grams still needed today; `nil` without targets.
    ///   - proteinTargetTomorrow: Tomorrow's protein target; `nil` without targets.
    public static func reminders(
        minuteOfDay: Int,
        now: Date,
        proteinToGoToday: Int?,
        proteinTargetTomorrow: Int?,
        calendar: Calendar = .current
    ) -> [ProteinReminder] {
        let minute = Swift.min(Swift.max(minuteOfDay, 0), 24 * 60 - 1)
        let today = calendar.startOfDay(for: now)
        var reminders: [ProteinReminder] = []

        if let grams = proteinToGoToday, grams > 0,
           let date = Self.wallClock(on: today, minute: minute, calendar: calendar), date > now {
            reminders.append(ProteinReminder(kind: .today, fireDate: date, grams: grams))
        }
        if let grams = proteinTargetTomorrow, grams > 0,
           let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
           let date = Self.wallClock(on: tomorrow, minute: minute, calendar: calendar) {
            reminders.append(ProteinReminder(kind: .tomorrow, fireDate: date, grams: grams))
        }
        return reminders
    }

    /// The wall-clock time on `day`, following daylight-saving changes.
    private static func wallClock(on day: Date, minute: Int, calendar: Calendar) -> Date? {
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = minute / 60
        components.minute = minute % 60
        return calendar.date(from: components)
    }
}
