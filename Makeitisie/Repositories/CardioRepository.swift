import Foundation
import MakeitisieCore
import SwiftData

/// Cardio sessions. Inserts and deletes are only staged: the service saves.
@MainActor
final class CardioRepository {
    private let context: ModelContext
    private let calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar
    }

    /// The session in progress, if any (the newest when an earlier run left
    /// more than one).
    func activeSession() throws -> CardioSession? {
        var descriptor = FetchDescriptor<CardioSession>(
            predicate: #Predicate<CardioSession> { $0.endedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Finished sessions, newest first.
    func finishedSessions(limit: Int? = nil) throws -> [CardioSession] {
        var descriptor = FetchDescriptor<CardioSession>(
            predicate: #Predicate<CardioSession> { $0.endedAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        if let limit {
            descriptor.fetchLimit = max(0, limit)
        }
        return try context.fetch(descriptor)
    }

    /// Finished sessions that started on `date`'s day.
    func finishedSessions(on date: Date) throws -> [CardioSession] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let descriptor = FetchDescriptor<CardioSession>(
            predicate: #Predicate<CardioSession> { $0.startedAt >= start && $0.startedAt < end },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        return try context.fetch(descriptor).filter(\.isFinished)
    }

    /// The newest finished session of `type`, for pre-filling settings.
    func lastFinished(of type: CardioType) throws -> CardioSession? {
        let raw = type.rawValue
        var descriptor = FetchDescriptor<CardioSession>(
            predicate: #Predicate<CardioSession> { $0.typeRaw == raw && $0.endedAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Every finished session as the stats read them, oldest first.
    func records() throws -> [CardioRecord] {
        try finishedSessions().reversed().compactMap(\.record)
    }

    func insert(type: CardioType, startedAt: Date, plan: IntervalPlan?) -> CardioSession {
        let session = CardioSession(type: type, startedAt: startedAt)
        context.insert(session)
        if let plan {
            let stored = CardioIntervalPlan(workSeconds: plan.workSeconds, restSeconds: plan.restSeconds, rounds: plan.rounds)
            context.insert(stored)
            session.intervalPlan = stored
        }
        return session
    }

    func delete(_ session: CardioSession) {
        context.delete(session)
    }
}

extension CardioSession {
    /// `nil` until finished.
    var record: CardioRecord? {
        guard let endedAt else { return nil }
        return CardioRecord(
            type: type,
            startedAt: startedAt,
            durationSeconds: Int(endedAt.timeIntervalSince(startedAt).rounded()),
            distanceKm: distanceKm,
            avgHeartRate: avgHeartRate,
            estimatedKcal: estimatedKcal
        )
    }

    var plan: IntervalPlan? {
        intervalPlan.map { IntervalPlan(workSeconds: $0.workSeconds, restSeconds: $0.restSeconds, rounds: $0.rounds) }
    }

    /// The interval timing; `nil` for steady cardio.
    var schedule: IntervalSchedule? {
        plan.map { IntervalSchedule(plan: $0, startedAt: startedAt) }
    }

    var machineSettings: CardioMachineSettings {
        CardioMachineSettings(speedKmh: speedKmh, inclinePercent: inclinePercent, level: level)
    }
}

/// Speed, incline and level; each optional because not every type or
/// machine shows them.
struct CardioMachineSettings: Equatable {
    var speedKmh: Double?
    var inclinePercent: Double?
    var level: Int?

    static let none = CardioMachineSettings(speedKmh: nil, inclinePercent: nil, level: nil)

    /// Keeps only what `type` uses.
    func applicable(to type: CardioType) -> CardioMachineSettings {
        CardioMachineSettings(
            speedKmh: type.settings.contains(.speed) ? speedKmh : nil,
            inclinePercent: type.settings.contains(.incline) ? inclinePercent : nil,
            level: type.settings.contains(.level) ? level : nil
        )
    }

    /// Starting values when a type has no earlier session.
    static func defaults(for type: CardioType) -> CardioMachineSettings {
        CardioMachineSettings(
            speedKmh: type == .run ? CardioRules.defaultRunSpeedKmh : CardioRules.defaultSpeedKmh,
            inclinePercent: type == .run ? 1 : CardioRules.defaultInclinePercent,
            level: CardioRules.defaultLevel
        ).applicable(to: type)
    }
}
