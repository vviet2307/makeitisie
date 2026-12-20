import Foundation
import MakeitisieCore
import OSLog
import UserNotifications

/// Keeps the evening protein reminder current. Notification text is fixed
/// once scheduled, so this reschedules after every food or target change,
/// when the setting changes and when the app becomes active.
///
/// Nothing happens until `start()`, which only the app calls at launch:
/// tests and previews never touch UserNotifications.
@MainActor
final class ProteinReminderScheduler {
    nonisolated static let identifiers = ProteinReminder.Kind.allCases.map(\.identifier)
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "ProteinReminder")

    private let nutrition: NutritionService
    private let settings: SettingsRepository
    private let calendar: Calendar
    private var isStarted = false
    private var pending: Task<Void, Never>?

    init(nutrition: NutritionService, settings: SettingsRepository, calendar: Calendar = .current) {
        self.nutrition = nutrition
        self.settings = settings
        self.calendar = calendar
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        nutrition.onChange = { [weak self] in
            self?.refresh()
        }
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

    /// Returns once every requested change has reached iOS.
    func waitForUpdates() async {
        await pending?.value
    }

    func permission() async -> NotificationPermission {
        await NotificationAuthorization.current()
    }

    /// Asks iOS once, the first time the reminder is turned on.
    func requestPermission() async -> NotificationPermission {
        markPermissionAsked()
        return await NotificationAuthorization.request()
    }

    /// The reminders the current food, targets and setting call for.
    func currentReminders(now: Date) -> [ProteinReminder] {
        do {
            let preferences = try settings.current()
            guard preferences.proteinReminderEnabled else { return [] }
            let today = try nutrition.day(now)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            return ProteinReminder.reminders(
                minuteOfDay: preferences.proteinReminderMinuteOfDay,
                now: now,
                proteinToGoToday: today.budget?.proteinToGo,
                proteinTargetTomorrow: try nutrition.targets(on: tomorrow)?.proteinG,
                calendar: calendar
            )
        } catch {
            // Without data, stay quiet rather than remind with wrong numbers.
            Self.logger.error("Could not read the protein reminder inputs: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func markPermissionAsked() {
        do {
            let current = try settings.current()
            guard !current.hasRequestedNotificationPermission else { return }
            current.hasRequestedNotificationPermission = true
            try settings.save()
        } catch {
            Self.logger.error("Could not save the permission flag: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - UserNotifications

    private nonisolated static func apply(_ reminders: [ProteinReminder]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        guard !reminders.isEmpty, await NotificationAuthorization.current() == .allowed else { return }
        for reminder in reminders {
            await schedule(reminder)
        }
    }

    private nonisolated static func schedule(_ reminder: ProteinReminder) async {
        guard reminder.fireDate > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.threadIdentifier = "protein-reminder"

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: reminder.kind.identifier, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            logger.error("Could not schedule the protein reminder: \(error.localizedDescription, privacy: .public)")
        }
    }
}
