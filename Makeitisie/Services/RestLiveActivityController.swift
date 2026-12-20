import ActivityKit
import Foundation
import MakeitisieCore
import OSLog

/// Starts, updates and ends the rest timer Live Activity.
///
/// Changes run one at a time and in order, so a quick "+15 s" followed by
/// "Skip rest" can never leave the older content showing. ActivityKit is
/// only touched from `nonisolated` helpers, so no activity object crosses
/// into the main actor.
@MainActor
final class RestLiveActivityController {
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "LiveActivity")

    private var pending: Task<Void, Never>?

    /// Makes the Live Activity show `state`, or ends it when `state` is nil.
    ///
    /// - Parameter canStart: Start an activity when none is showing. Only for
    ///   a new rest begun in the app: iOS refuses to start one from the
    ///   background, and a rest the user swiped away should stay away.
    func sync(to state: RestActivityState?, canStart: Bool) {
        let previous = pending
        pending = Task {
            await previous?.value
            await Self.apply(state, canStart: canStart)
        }
    }

    /// Returns once every requested change has reached ActivityKit. Live
    /// Activity buttons wait for this, because iOS may suspend the app as
    /// soon as the button's intent returns.
    func waitForUpdates() async {
        await pending?.value
    }

    private nonisolated static func apply(_ state: RestActivityState?, canStart: Bool) async {
        let activities = Activity<RestActivityAttributes>.activities
        guard let state else {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }

        let content = ActivityContent(state: state, staleDate: state.staleDate)
        if let current = activities.first {
            await current.update(content)
            // Only one rest timer at a time; close any left by an earlier run.
            for duplicate in activities.dropFirst() {
                await duplicate.end(nil, dismissalPolicy: .immediate)
            }
        } else if canStart {
            start(with: content)
        }
    }

    private nonisolated static func start(with content: ActivityContent<RestActivityState>) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            logger.info("Live Activities are turned off for Makeitisie.")
            return
        }
        do {
            _ = try Activity.request(attributes: RestActivityAttributes(), content: content, pushType: nil)
        } catch {
            // The in-app timer and the notification still work without it.
            logger.error("Could not start the rest Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }
}
