import Foundation
import MakeitisieCore
import OSLog

/// Mirrors the workout timer (and in Duo mode the partner's turn) on the
/// Lock Screen, in the Dynamic Island and in the rest notifications, and
/// routes Live Activity buttons back to it.
///
/// Every timer change goes through `WorkoutTimerStore`, whether it comes from
/// the workout screen or from a Live Activity button, so this is the one
/// place that keeps iOS in step. Nothing happens until `start()`, which only
/// the app calls at launch: tests and previews never touch ActivityKit or
/// UserNotifications.
@MainActor
final class RestTimerCoordinator {
    private static let logger = Logger(subsystem: "Makeitisie", category: "RestTimer")

    private let workouts: WorkoutSessionService
    private let settings: SettingsRepository
    private let liveActivity: RestLiveActivityController
    private let notifications: RestNotificationScheduler
    private var isStarted = false

    init(
        workouts: WorkoutSessionService,
        settings: SettingsRepository,
        liveActivity: RestLiveActivityController,
        notifications: RestNotificationScheduler
    ) {
        self.workouts = workouts
        self.settings = settings
        self.liveActivity = liveActivity
        self.notifications = notifications
    }

    private var timer: WorkoutTimerStore { workouts.timer }

    /// Connects the timer to iOS. Also closes Live Activities and alerts
    /// left behind by a previous run, or brings them up to date.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        notifications.becomeNotificationDelegate()
        timer.onChange = { [weak self] previous, current in
            self?.timerDidChange(from: previous, to: current)
        }
        RestTimerActionRouter.handler = { [weak self] action in
            await self?.perform(action)
        }
        refresh()
    }

    /// Re-applies the current timer, e.g. after the weight unit or the rest
    /// alert setting changed. Does nothing before `start()`.
    func refresh() {
        guard isStarted else { return }
        let state = timer.state
        liveActivity.sync(to: content(for: state), canStart: false)
        notifications.sync(to: state, unit: weightUnit, isNewRest: false)
    }

    func notificationPermission() async -> NotificationPermission {
        await notifications.permission()
    }

    func requestNotificationPermission() async -> NotificationPermission {
        await notifications.requestPermission()
    }

    // MARK: - Private

    private func timerDidChange(from previous: WorkoutTimerState, to current: WorkoutTimerState) {
        let isNewRest = current.startsNewRest(after: previous)
        liveActivity.sync(to: content(for: current), canStart: isNewRest)
        notifications.sync(to: current, unit: weightUnit, isNewRest: isNewRest)
    }

    /// Runs a Live Activity button and returns once iOS has the result: the
    /// app may be suspended right after.
    private func perform(_ action: RestTimerAction) async {
        let before = timer.state
        switch action {
        case .skipRest:
            workouts.skipRest()
        case .extendRest:
            workouts.extendRest()
        }
        if timer.state == before {
            // Nothing to do, e.g. a button on an outdated activity: make the
            // Lock Screen show the real state.
            refresh()
        }
        await liveActivity.waitForUpdates()
        await notifications.waitForUpdates()
    }

    private func content(for state: WorkoutTimerState) -> RestActivityState? {
        RestActivityState(state: state, unit: weightUnit)
    }

    private var weightUnit: WeightUnit {
        do {
            return try settings.current().weightUnit
        } catch {
            Self.logger.error("Could not read the weight unit: \(error.localizedDescription, privacy: .public)")
            return .kg
        }
    }
}
