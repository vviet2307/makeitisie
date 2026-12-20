import ActivityKit
import Foundation
import MakeitisieCore
import OSLog
import UserNotifications

/// Keeps the cardio Live Activity and the interval cues in step with the
/// session in progress. Nothing happens until `start()`, which only the app
/// calls at launch: tests and previews never touch ActivityKit or
/// UserNotifications.
@MainActor
final class CardioCoordinator {
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "Cardio")

    private let cardio: CardioService
    private let settings: SettingsRepository
    private let liveActivity = CardioLiveActivityController()
    private let cues = CardioCueScheduler()
    private var isStarted = false

    init(cardio: CardioService, settings: SettingsRepository) {
        self.cardio = cardio
        self.settings = settings
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        cardio.onChange = { [weak self] change in
            self?.handle(change)
        }
        refresh()
    }

    /// Re-reads the session: at launch, when the app becomes active and at
    /// each interval change while the app is open.
    func refresh(now: Date = .now) {
        sync(now: now, canStartActivity: false)
    }

    /// Returns once every requested change has reached iOS.
    func waitForUpdates() async {
        await liveActivity.waitForUpdates()
        await cues.waitForUpdates()
    }

    private func handle(_ change: CardioChange) {
        switch change {
        case .started:
            sync(now: .now, canStartActivity: true, asksPermission: true)
        case .updated, .ended:
            sync(now: .now, canStartActivity: false)
        }
    }

    private func sync(now: Date, canStartActivity: Bool, asksPermission: Bool = false) {
        guard isStarted else { return }
        let session: CardioSession?
        do {
            session = try cardio.activeSession()
        } catch {
            Self.logger.error("Could not read the cardio session: \(error.localizedDescription, privacy: .public)")
            return
        }
        guard let session else {
            liveActivity.sync(to: nil, canStart: false)
            cues.sync(to: [], asksPermission: false)
            return
        }
        let schedule = session.schedule
        let state = CardioActivityState.make(type: session.type, startedAt: session.startedAt, schedule: schedule, now: now)
        liveActivity.sync(to: state, canStart: canStartActivity)
        let upcoming = schedule.map { IntervalCue.cues(for: $0, after: now) } ?? []
        cues.sync(to: upcoming, asksPermission: asksPermission && !upcoming.isEmpty && shouldAskPermission())
    }

    /// Asks iOS once, the first time cues are useful, unless an earlier
    /// prompt already ran.
    private func shouldAskPermission() -> Bool {
        do {
            let current = try settings.current()
            guard !current.hasRequestedNotificationPermission else { return false }
            current.hasRequestedNotificationPermission = true
            try settings.save()
            return true
        } catch {
            Self.logger.error("Could not save the permission flag: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

/// Starts, updates and ends the cardio Live Activity, one change at a time
/// and in order. ActivityKit is only touched from `nonisolated` helpers.
@MainActor
final class CardioLiveActivityController {
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "CardioLiveActivity")

    private var pending: Task<Void, Never>?

    /// Shows `state`, or ends the activity when `state` is nil.
    ///
    /// - Parameter canStart: Start one when none is showing. Only when a
    ///   session starts in the app: iOS refuses from the background, and an
    ///   activity the user swiped away should stay away.
    func sync(to state: CardioActivityState?, canStart: Bool) {
        let previous = pending
        pending = Task {
            await previous?.value
            await Self.apply(state, canStart: canStart)
        }
    }

    func waitForUpdates() async {
        await pending?.value
    }

    private nonisolated static func apply(_ state: CardioActivityState?, canStart: Bool) async {
        let activities = Activity<CardioActivityAttributes>.activities
        guard let state else {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        let content = ActivityContent(state: state, staleDate: state.staleDate)
        if let current = activities.first {
            await current.update(content)
            for duplicate in activities.dropFirst() {
                await duplicate.end(nil, dismissalPolicy: .immediate)
            }
        } else if canStart {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                logger.info("Live Activities are turned off for Makeitisie.")
                return
            }
            do {
                _ = try Activity.request(attributes: CardioActivityAttributes(), content: content, pushType: nil)
            } catch {
                // The session screen works without it.
                logger.error("Could not start the cardio Live Activity: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

/// Interval cues as notifications, for when the phone is locked. Each sync
/// replaces every pending cue; changes run one at a time and in order.
@MainActor
final class CardioCueScheduler {
    nonisolated static let identifiers = IntervalCue.allIdentifiers()
    nonisolated private static let logger = Logger(subsystem: "Makeitisie", category: "CardioCues")

    private var pending: Task<Void, Never>?

    func sync(to cues: [IntervalCue], asksPermission: Bool) {
        let previous = pending
        pending = Task {
            await previous?.value
            if asksPermission {
                _ = await NotificationAuthorization.request()
            }
            await Self.apply(cues)
        }
    }

    func waitForUpdates() async {
        await pending?.value
    }

    private nonisolated static func apply(_ cues: [IntervalCue]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        if cues.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
            return
        }
        guard await NotificationAuthorization.current() == .allowed else { return }
        for cue in cues {
            await schedule(cue)
        }
    }

    private nonisolated static func schedule(_ cue: IntervalCue) async {
        let now = Date.now
        guard cue.fireDate > now else { return }
        let content = UNMutableNotificationContent()
        content.title = cue.title
        content.body = cue.body
        content.sound = .default
        content.threadIdentifier = "cardio-intervals"
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: cue.fireDate.timeIntervalSince(now), repeats: false)
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: cue.identifier, content: content, trigger: trigger))
        } catch {
            logger.error("Could not schedule an interval cue: \(error.localizedDescription, privacy: .public)")
        }
    }
}
