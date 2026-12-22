import Foundation
import MakeitisieCore
import OSLog
import UserNotifications

/// Keeps the "Gym day" reminders current: rescheduled when the app opens or
/// closes (a workout, a rest mark or a program change may have happened) and
/// when its settings change.
///
/// Nothing happens until `start()`, which only the app calls at launch:
/// tests and previews never touch UserNotifications.
@MainActor
final class GymReminderScheduler {
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "GymReminder")

    private let settings: SettingsRepository
    private let programs: ProgramRepository
    private let attendance: AttendanceRepository
    private let calendar: Calendar
    private var isStarted = false
    private var pending: Task<Void, Never>?

    init(settings: SettingsRepository, programs: ProgramRepository, attendance: AttendanceRepository, calendar: Calendar = .current) {
        self.settings = settings
        self.programs = programs
        self.attendance = attendance
        self.calendar = calendar
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        refresh()
    }

    /// Replaces the pending reminders with what is true now.
    func refresh(now: Date = .now) {
        guard isStarted else { return }
        let reminders = currentReminders(now: now)
        let previous = pending
        pending = Task {
            await previous?.value
            await Self.apply(reminders)
        }
    }

    /// The reminders the settings, the program and the marked days call for.
    func currentReminders(now: Date) -> [GymReminder] {
        do {
            let preferences = try settings.current()
            guard preferences.gymReminderEnabled else { return [] }
            let today = calendar.startOfDay(for: now)
            let settled = try attendance.records()
                .filter { $0.day >= today && $0.status != .missed }
                .map(\.day)
            return GymReminder.reminders(
                minuteOfDay: preferences.gymReminderMinuteOfDay,
                plannedWeekdays: Set(preferences.plannedWeekdays),
                settledDays: Set(settled),
                nextWorkout: try programs.activeProgram()?.nextDay?.name,
                now: now,
                calendar: calendar
            )
        } catch {
            Self.logger.error("Could not read the gym reminder inputs: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    // MARK: - UserNotifications

    private nonisolated static func apply(_ reminders: [GymReminder]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: GymReminder.allIdentifiers)
        guard !reminders.isEmpty, await NotificationAuthorization.current() == .allowed else { return }
        for reminder in reminders {
            await schedule(reminder)
        }
    }

    private nonisolated static func schedule(_ reminder: GymReminder) async {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = "gym-reminder"

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        do {
            try await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
            )
        } catch {
            logger.error("Could not schedule a gym reminder: \(error.localizedDescription, privacy: .public)")
        }
    }
}
