import Foundation
import MakeitisieCore
import Observation
import SwiftData

/// The session in progress, for the Resume card.
struct ActiveCardio: Equatable {
    let type: CardioType
    let startedAt: Date
    let plan: IntervalPlan?
}

/// "Start Incline walk again" with the last session's settings.
struct CardioQuickStart: Equatable {
    let type: CardioType
    let options: CardioStartOptions
}

/// A finished session in the history list.
struct CardioSessionRow: Identifiable {
    let id: PersistentIdentifier
    let session: CardioSession
    let type: CardioType
    let startedAt: Date
    let durationSeconds: Int
    let distanceKm: Double?
    let avgHeartRate: Int?
    let estimatedKcal: Int?

    init?(_ session: CardioSession) {
        guard let record = session.record else { return nil }
        self.id = session.persistentModelID
        self.session = session
        self.type = record.type
        self.startedAt = record.startedAt
        self.durationSeconds = record.durationSeconds
        self.distanceKm = record.distanceKm
        self.avgHeartRate = record.avgHeartRate
        self.estimatedKcal = record.estimatedKcal.map { Int($0.rounded()) }
    }
}

/// The Workout tab's Cardio mode: the session in progress or the ways to
/// start one, this week against last, and recent sessions.
@MainActor
@Observable
final class CardioHomeViewModel {
    enum State: Equatable {
        case loading
        case ready
        case failed(String)
    }

    /// What "Start again" did.
    enum QuickStartResult: Equatable {
        /// The session is running: open the live screen.
        case started
        /// Starting needs a look first (the HIIT notice): open the start sheet.
        case needsReview(CardioType)
        /// Nothing started; the error is shown.
        case failed
    }

    private(set) var state: State = .loading
    private(set) var active: ActiveCardio?
    private(set) var quickStart: CardioQuickStart?
    /// Newest first.
    private(set) var recent: [CardioSessionRow] = []
    private(set) var thisWeek: CardioWeek?
    private(set) var lastWeek: CardioWeek?
    private(set) var weeklyTargetMinutes = 150
    /// 3+ interval sessions in 7 days while in a calorie deficit.
    private(set) var suggestsZone2 = false
    private(set) var distanceUnit: DistanceUnit = .km
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var deletion = PresentedItem<CardioSessionRow>()
    var errorAlert = ErrorAlert()

    /// Set once per launch when an interrupted session is found, so the app
    /// reopens it instead of showing the overview.
    private var hasCheckedForRestore = false
    private var shouldOpenRestoredSession = false

    private let cardio: CardioService
    private let settings: SettingsRepository

    init(services: AppServices) {
        self.cardio = services.cardio
        self.settings = services.settings
    }

    var isActive: Bool { active != nil }

    func load(now: Date = .now) {
        do {
            let overview = try cardio.overview(now: now)
            active = overview.active.map { ActiveCardio(type: $0.type, startedAt: $0.startedAt, plan: $0.plan) }
            if active != nil, !hasCheckedForRestore {
                shouldOpenRestoredSession = true
            }
            hasCheckedForRestore = true

            recent = overview.recent.compactMap(CardioSessionRow.init)
            thisWeek = overview.thisWeek
            lastWeek = overview.lastWeek
            suggestsZone2 = overview.suggestsZone2
            quickStart = try recent.first.map { last in
                CardioQuickStart(type: last.type, options: try cardio.startOptions(for: last.type))
            }
            let current = try settings.current()
            weeklyTargetMinutes = current.weeklyCardioTargetMinutes
            distanceUnit = DistanceUnit(weightUnit: current.weightUnit)
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// `true` once after launch when an interrupted session should be reopened.
    func consumeRestoreRequest() -> Bool {
        defer { shouldOpenRestoredSession = false }
        return shouldOpenRestoredSession
    }

    /// Starts the last type again with its last settings, unless the HIIT
    /// notice applies: then the start sheet shows it first.
    func startAgain(now: Date = .now) -> QuickStartResult {
        guard let quickStart else { return .failed }
        do {
            if try cardio.suggestsZone2(beforeStarting: quickStart.type, now: now) {
                return .needsReview(quickStart.type)
            }
            try cardio.start(quickStart.type, options: quickStart.options, now: now)
            load(now: now)
            return .started
        } catch {
            errorAlert.show(error)
            return .failed
        }
    }

    func delete(_ row: CardioSessionRow) {
        do {
            try cardio.delete(row.session)
            deletedCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }

    /// "5.0 km/h · 10 %" or "30 s / 1:30 × 8", under the Start again button.
    func detail(for quickStart: CardioQuickStart) -> String? {
        if let plan = quickStart.options.plan {
            return plan.summary
        }
        return CardioFormat.machine(quickStart.options.machine, unit: distanceUnit)
    }

    /// "Fri 18 Dec · 45 min · 3.2 km"
    func summary(for row: CardioSessionRow) -> String {
        let parts = [
            row.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)),
            CardioFormat.duration(row.durationSeconds),
            row.distanceKm.map { CardioFormat.distance(km: $0, unit: distanceUnit) },
            row.avgHeartRate.map { CardioFormat.heartRate($0) },
        ].compactMap { $0 }
        return parts.joined(separator: " · ")
    }
}
