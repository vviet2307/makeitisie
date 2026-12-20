import Foundation
import MakeitisieCore
import SwiftData

enum CardioServiceError: LocalizedError, Equatable {
    case sessionInProgress
    case workoutInProgress
    case sessionFinished
    case futureSession

    var errorDescription: String? {
        switch self {
        case .sessionInProgress: "A cardio session is already in progress."
        case .workoutInProgress: "A lift workout is in progress."
        case .sessionFinished: "This cardio session is already finished."
        case .futureSession: "A session can't start in the future."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .sessionInProgress, .workoutInProgress: "Finish or discard it first."
        case .sessionFinished, .futureSession: nil
        }
    }
}

/// What changed, for the Live Activity and the interval cues.
enum CardioChange {
    case started
    case updated
    case ended
}

/// Chosen before starting: machine settings and, for intervals, the plan.
struct CardioStartOptions: Equatable {
    var machine: CardioMachineSettings
    var plan: IntervalPlan?
}

/// What calorie estimates are based on.
struct CardioEnergyContext: Equatable {
    let bodyWeightKg: Double
    /// No weigh-in yet, so the default weight is used.
    let usesDefaultWeight: Bool
    /// Estimated from the profile's age; `nil` when unknown.
    let maxHeartRate: Int?

    func estimate(type: CardioType, details: CardioDetails) -> CardioEnergyEstimate {
        CardioEnergy.estimate(CardioEnergyInput(
            type: type,
            durationSeconds: details.durationSeconds,
            bodyWeightKg: bodyWeightKg,
            speedKmh: details.speedKmh,
            inclinePercent: details.inclinePercent,
            rpe: details.rpe,
            avgHeartRate: details.avgHeartRate,
            maxHeartRate: maxHeartRate
        ))
    }
}

/// The Cardio home screen in one read.
struct CardioOverview {
    let active: CardioSession?
    /// Finished sessions, newest first.
    let recent: [CardioSession]
    let thisWeek: CardioWeek?
    let lastWeek: CardioWeek?
    /// Already 3+ interval sessions in 7 days while in a calorie deficit.
    let suggestsZone2: Bool
}

/// Runs cardio sessions: start (only when nothing else is running), adjust
/// machine settings, finish with details and a calorie estimate, discard,
/// log a past session or delete one. Finished sessions count as cardio days
/// for attendance. Every change is one atomic save, followed by `onChange`.
@MainActor
final class CardioService {
    static let recentLimit = 10

    var onChange: (@MainActor (CardioChange) -> Void)?

    private let context: ModelContext
    private let repository: CardioRepository
    private let workouts: WorkoutSessionRepository
    private let attendance: AttendanceRepository
    private let settings: SettingsRepository
    private let bodyWeight: any BodyWeightSource
    private let nutrition: NutritionService
    private let calendar: Calendar

    init(
        context: ModelContext,
        repository: CardioRepository,
        workouts: WorkoutSessionRepository,
        attendance: AttendanceRepository,
        settings: SettingsRepository,
        bodyWeight: any BodyWeightSource,
        nutrition: NutritionService,
        calendar: Calendar = .current
    ) {
        self.context = context
        self.repository = repository
        self.workouts = workouts
        self.attendance = attendance
        self.settings = settings
        self.bodyWeight = bodyWeight
        self.nutrition = nutrition
        self.calendar = calendar
    }

    // MARK: - Reading

    func activeSession() throws -> CardioSession? {
        try repository.activeSession()
    }

    func overview(now: Date = .now) throws -> CardioOverview {
        let records = try repository.records()
        let weeks = CardioStats.weeks(records, endingAt: now, count: 2, calendar: calendar)
        let hiitSessions = HIITGuard.count(in: records, endingAt: now)
        return CardioOverview(
            active: try repository.activeSession(),
            recent: try repository.finishedSessions(limit: Self.recentLimit),
            thisWeek: weeks.last,
            lastWeek: weeks.count > 1 ? weeks.first : nil,
            suggestsZone2: HIITGuard.suggestsZone2(sessions: hiitSessions, isInDeficit: try nutrition.isInDeficit(on: now))
        )
    }

    /// Finished sessions as the stats read them, oldest first.
    func records() throws -> [CardioRecord] {
        try repository.records()
    }

    /// The last session's settings for `type`, else defaults. A setting left
    /// out last time stays out.
    func startOptions(for type: CardioType) throws -> CardioStartOptions {
        let last = try repository.lastFinished(of: type)
        return CardioStartOptions(
            machine: last?.machineSettings.applicable(to: type) ?? .defaults(for: type),
            plan: type == .intervals ? (last?.plan ?? .default) : nil
        )
    }

    /// Starting `type` now would make 3+ interval sessions in 7 days while
    /// in a deficit.
    func suggestsZone2(beforeStarting type: CardioType, now: Date = .now) throws -> Bool {
        guard type == .intervals else { return false }
        let sessions = HIITGuard.count(in: try repository.records(), endingAt: now) + 1
        return HIITGuard.suggestsZone2(sessions: sessions, isInDeficit: try nutrition.isInDeficit(on: now))
    }

    func energyContext() throws -> CardioEnergyContext {
        let latest = try bodyWeight.samples().last?.kg
        let profile = try settings.current()
        let age = profile.birthYear.map { calendar.component(.year, from: .now) - $0 }
        let maxHeartRate = age.flatMap { TargetCalculator.ageRange.contains($0) ? HeartRate.estimatedMax(age: $0) : nil }
        return CardioEnergyContext(
            bodyWeightKg: latest ?? BodyWeightRules.defaultKilograms,
            usesDefaultWeight: latest == nil,
            maxHeartRate: maxHeartRate
        )
    }

    func distanceUnit() throws -> DistanceUnit {
        DistanceUnit(weightUnit: try settings.current().weightUnit)
    }

    // MARK: - Session

    /// Starts `type` now. Refused while a cardio session or a lift workout
    /// is running.
    @discardableResult
    func start(_ type: CardioType, options: CardioStartOptions, now: Date = .now) throws -> CardioSession {
        guard try repository.activeSession() == nil else { throw CardioServiceError.sessionInProgress }
        guard try workouts.activeSession() == nil else { throw CardioServiceError.workoutInProgress }
        let plan = type == .intervals ? (options.plan ?? .default) : nil
        if let plan, !plan.isValid {
            throw CardioError.invalidIntervalPlan
        }
        let machine = try Self.validated(options.machine.applicable(to: type))
        let session = try context.saveChanges {
            let session = repository.insert(type: type, startedAt: now, plan: plan)
            Self.apply(machine, to: session)
            return session
        }
        onChange?(.started)
        return session
    }

    /// Speed, incline or level changed mid-session.
    func updateMachineSettings(_ session: CardioSession, to machine: CardioMachineSettings) throws {
        guard !session.isFinished else { throw CardioServiceError.sessionFinished }
        let valid = try Self.validated(machine.applicable(to: session.type))
        try context.saveChanges {
            Self.apply(valid, to: session)
        }
        onChange?(.updated)
    }

    /// The finish sheet's starting values: the time so far (1 min to 6 h)
    /// and the session's machine settings.
    func finishDetails(for session: CardioSession, now: Date = .now) -> CardioDetails {
        let elapsed = Int(now.timeIntervalSince(session.startedAt).rounded())
        let range = CardioRules.durationRange
        return CardioDetails(
            durationSeconds: min(max(elapsed, range.lowerBound), range.upperBound),
            speedKmh: session.speedKmh,
            inclinePercent: session.inclinePercent,
            level: session.level
        )
    }

    /// Ends the session with `details`: the duration sets the end time, and
    /// the day counts as a cardio day.
    func finish(_ session: CardioSession, details: CardioDetails) throws {
        guard !session.isFinished else { throw CardioServiceError.sessionFinished }
        let valid = try details.validated()
        let estimate = try energyContext().estimate(type: session.type, details: valid)
        try context.saveChanges {
            Self.apply(valid, estimate: estimate, to: session)
            try attendance.recordTraining(.cardio, on: session.startedAt)
        }
        onChange?(.ended)
    }

    /// Deletes the session in progress.
    func discard(_ session: CardioSession) throws {
        guard !session.isFinished else { throw CardioServiceError.sessionFinished }
        try context.saveChanges {
            repository.delete(session)
        }
        onChange?(.ended)
    }

    /// Records a session that wasn't timed in the app.
    @discardableResult
    func logPast(_ type: CardioType, startedAt: Date, details: CardioDetails, now: Date = .now) throws -> CardioSession {
        guard startedAt <= now else { throw CardioServiceError.futureSession }
        let valid = try details.validated()
        let estimate = try energyContext().estimate(type: type, details: valid)
        let session = try context.saveChanges {
            let session = repository.insert(type: type, startedAt: startedAt, plan: nil)
            Self.apply(valid, estimate: estimate, to: session)
            try attendance.recordTraining(.cardio, on: startedAt)
            return session
        }
        onChange?(.updated)
        return session
    }

    /// Deletes a finished session. When it was the day's only cardio, the
    /// day stops counting as a cardio day.
    func delete(_ session: CardioSession) throws {
        guard session.isFinished else { throw CardioServiceError.sessionInProgress }
        let day = session.startedAt
        try context.saveChanges {
            let others = try repository.finishedSessions(on: day).filter { $0 !== session }
            repository.delete(session)
            if others.isEmpty {
                try attendance.removeTraining(.cardio, on: day)
            }
        }
        onChange?(.updated)
    }

    // MARK: - Helpers

    private static func validated(_ machine: CardioMachineSettings) throws -> CardioMachineSettings {
        let check = CardioDetails(
            durationSeconds: CardioRules.durationRange.lowerBound,
            speedKmh: machine.speedKmh,
            inclinePercent: machine.inclinePercent,
            level: machine.level
        )
        _ = try check.validated()
        return machine
    }

    private static func apply(_ machine: CardioMachineSettings, to session: CardioSession) {
        session.speedKmh = machine.speedKmh
        session.inclinePercent = machine.inclinePercent
        session.level = machine.level
    }

    private static func apply(_ details: CardioDetails, estimate: CardioEnergyEstimate, to session: CardioSession) {
        let machine = CardioMachineSettings(speedKmh: details.speedKmh, inclinePercent: details.inclinePercent, level: details.level)
        apply(machine.applicable(to: session.type), to: session)
        session.endedAt = session.startedAt.addingTimeInterval(TimeInterval(details.durationSeconds))
        session.distanceKm = details.distanceKm
        session.avgHeartRate = details.avgHeartRate
        session.rpe = details.rpe
        session.estimatedKcal = Double(estimate.kcal)
    }
}
