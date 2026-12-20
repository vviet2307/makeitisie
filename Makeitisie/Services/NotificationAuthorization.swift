import Foundation
import OSLog
import UserNotifications

/// Whether iOS lets the app show notifications.
enum NotificationPermission: Sendable {
    case notDetermined
    case allowed
    case denied
}

/// Reads and requests notification permission, shared by the rest alerts
/// and the protein reminder. `nonisolated` and `Sendable` in and out, so it
/// can run off the main actor.
enum NotificationAuthorization {
    private static let logger = Logger(subsystem: "Makeitisie", category: "Notifications")

    static func current() async -> NotificationPermission {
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

    /// Shows the iOS prompt if it has never been answered, then reports the
    /// result.
    static func request() async -> NotificationPermission {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
        }
        return await current()
    }
}
