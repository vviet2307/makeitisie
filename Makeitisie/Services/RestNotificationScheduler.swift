import Foundation
import MakeitisieCore
import OSLog
import UserNotifications

/// Whether iOS lets the app show notifications.
enum NotificationPermission: Sendable {
    case notDetermined
    case allowed
    case denied
}

/// The "Time for your next set" notification. At most one is pending: it is
/// replaced whenever the rest changes and removed when the rest ends.
///
/// Changes run one at a time and in order, like the Live Activity's.
/// UserNotifications is only touched from `nonisolated` helpers that take
/// and return `Sendable` values.
@MainActor
final class RestNotificationScheduler {
    nonisolated static let requestIdentifier = "rest-timer.target"
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "RestNotification")

    private let settings: SettingsRepository
    private let presenter = RestAlertPresenter()
    private var pending: Task<Void, Never>?

    init(settings: SettingsRepository) {
        self.settings = settings
    }

    /// Lets the rest alert play its sound while the app is open. Call once,
    /// early at launch; iOS keeps only a weak reference to the delegate.
    func becomeNotificationDelegate() {
        UNUserNotificationCenter.current().delegate = presenter
    }

    /// Schedules the alert for the current rest, or removes it.
    ///
    /// - Parameter isNewRest: The first rest asks for notification
    ///   permission, once, right when the user sees why it is useful.
    func sync(to phase: WorkoutTimerPhase, unit: WeightUnit, isNewRest: Bool) {
        let preferences = alertPreferences()
        let alert = preferences.isEnabled ? RestAlert(phase: phase, unit: unit, now: .now) : nil
        let asksPermission = isNewRest && preferences.isEnabled && !preferences.hasAskedPermission
        if asksPermission {
            markPermissionAsked()
        }
        enqueue {
            if asksPermission {
                _ = await Self.requestAuthorization()
            }
            if let alert {
                await Self.schedule(alert)
            } else {
                Self.removeAlert()
            }
        }
    }

    /// Returns once every requested change has reached iOS.
    func waitForUpdates() async {
        await pending?.value
    }

    func permission() async -> NotificationPermission {
        await Self.currentPermission()
    }

    /// Shows the iOS permission prompt if the user has never answered it.
    func requestPermission() async -> NotificationPermission {
        markPermissionAsked()
        return await Self.requestAuthorization()
    }

    // MARK: - Settings

    private struct AlertPreferences {
        let isEnabled: Bool
        let hasAskedPermission: Bool
    }

    private func alertPreferences() -> AlertPreferences {
        do {
            let current = try settings.current()
            return AlertPreferences(
                isEnabled: current.restNotificationsEnabled,
                hasAskedPermission: current.hasRequestedNotificationPermission
            )
        } catch {
            // Without settings, stay quiet rather than prompt or alert unasked.
            Self.logger.error("Could not read alert settings: \(error.localizedDescription, privacy: .public)")
            return AlertPreferences(isEnabled: false, hasAskedPermission: true)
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

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = pending
        pending = Task {
            await previous?.value
            await work()
        }
    }

    // MARK: - UserNotifications

    private nonisolated static func currentPermission() async -> NotificationPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .authorized, .provisional, .ephemeral:
            return .allowed
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }

    private nonisolated static func requestAuthorization() async -> NotificationPermission {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
        }
        return await currentPermission()
    }

    private nonisolated static func schedule(_ alert: RestAlert) async {
        guard await currentPermission() == .allowed else { return }
        let center = UNUserNotificationCenter.current()
        // The previous rest's alert is outdated as soon as a new one is due.
        center.removeDeliveredNotifications(withIdentifiers: [requestIdentifier])

        // The permission prompt may have been open past the target.
        let now = Date.now
        guard alert.fireDate > now else {
            center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
            return
        }

        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.threadIdentifier = requestIdentifier
        // Breaks through Focus when the Time Sensitive Notifications capability
        // is added; delivered as a normal notification otherwise.
        content.interruptionLevel = .timeSensitive

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: alert.delay(from: now), repeats: false)
        let request = UNNotificationRequest(identifier: requestIdentifier, content: content, trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            logger.error("Could not schedule the rest alert: \(error.localizedDescription, privacy: .public)")
        }
    }

    private nonisolated static func removeAlert() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [requestIdentifier])
    }
}

/// Decides how notifications look while the app is open. The rest alert
/// only plays its sound: the timer on screen already shows the rest is over.
final class RestAlertPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        notification.request.identifier == RestNotificationScheduler.requestIdentifier
            ? [.sound]
            : [.banner, .sound]
    }
}
