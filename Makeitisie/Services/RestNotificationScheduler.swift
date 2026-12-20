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

/// The rest notifications: "Time for your next set" at the target and a
/// gentle nudge at the range maximum ("Rest is long", or in Duo mode "Alex,
/// time to wrap up" while the partner is still lifting). At most one of each
/// is pending: they are replaced whenever the timer changes and removed when
/// the rest ends.
///
/// Changes run one at a time and in order, like the Live Activity's.
/// UserNotifications is only touched from `nonisolated` helpers that take
/// and return `Sendable` values.
@MainActor
final class RestNotificationScheduler {
    nonisolated static let identifiers = RestAlert.Kind.allCases.map(\.identifier)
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

    /// Schedules the alerts for the current timer, or removes them.
    ///
    /// - Parameter isNewRest: The first rest asks for notification
    ///   permission, once, right when the user sees why it is useful. A new
    ///   rest also clears the previous rest's delivered alerts.
    func sync(to state: WorkoutTimerState, unit: WeightUnit, isNewRest: Bool) {
        let preferences = alertPreferences()
        let alerts = preferences.isEnabled ? RestAlert.alerts(for: state, unit: unit, now: .now) : []
        let asksPermission = isNewRest && preferences.isEnabled && !preferences.hasAskedPermission
        if asksPermission {
            markPermissionAsked()
        }
        enqueue {
            if asksPermission {
                _ = await Self.requestAuthorization()
            }
            await Self.apply(alerts, clearsDelivered: isNewRest || alerts.isEmpty)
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

    /// Replaces every pending rest alert with `alerts`.
    private nonisolated static func apply(_ alerts: [RestAlert], clearsDelivered: Bool) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        if clearsDelivered {
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }
        guard !alerts.isEmpty, await currentPermission() == .allowed else { return }
        for alert in alerts {
            await schedule(alert)
        }
    }

    private nonisolated static func schedule(_ alert: RestAlert) async {
        // The permission prompt may have been open past the fire date.
        let now = Date.now
        guard alert.fireDate > now else { return }

        let identifier = alert.kind.identifier
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.threadIdentifier = "rest-timer"
        // The target alert breaks through Focus when the Time Sensitive
        // Notifications capability is added; the nudges stay gentle.
        content.interruptionLevel = alert.kind == .target ? .timeSensitive : .active

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: alert.delay(from: now), repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            logger.error("Could not schedule a rest alert: \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// Decides how notifications look while the app is open, where the timer on
/// screen already says it all: the target alert and the partner nudge only
/// play their sound, and the long-rest nudge stays silent (the timer shows
/// "Rest is long" in orange).
final class RestAlertPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        switch notification.request.identifier {
        case RestAlert.Kind.longRest.identifier:
            []
        case RestAlert.Kind.target.identifier, RestAlert.Kind.partnerOverdue.identifier:
            [.sound]
        default:
            [.banner, .sound]
        }
    }
}
