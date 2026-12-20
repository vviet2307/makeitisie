import Foundation
import MakeitisieCore
import SwiftData

enum AttendanceError: LocalizedError, Equatable {
    case futureDay
    case dayHasWorkout

    var errorDescription: String? {
        switch self {
        case .futureDay:
            "Days that haven't happened yet can't be marked."
        case .dayHasWorkout:
            "This day has a logged workout, so it stays a gym day."
        }
    }
}

/// One `AttendanceDay` per calendar day.
@MainActor
final class AttendanceRepository {
    private let context: ModelContext
    private let calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .current) {
        self.context = context
        self.calendar = calendar
    }

    func entry(on date: Date) throws -> AttendanceDay? {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        var descriptor = FetchDescriptor<AttendanceDay>(
            predicate: #Predicate<AttendanceDay> { $0.day >= start && $0.day < end }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Every stored mark, oldest first, as the attendance tracker reads them.
    func records() throws -> [AttendanceRecord] {
        let descriptor = FetchDescriptor<AttendanceDay>(sortBy: [SortDescriptor(\.day)])
        return try context.fetch(descriptor).map { entry in
            AttendanceRecord(day: entry.day, status: entry.status, kind: entry.kind)
        }
    }

    /// Marks `date` as trained. Logged training replaces a manual "rest" or
    /// "missed" mark, and a lift plus cardio on the same day becomes "both".
    /// The caller saves.
    func recordTraining(_ kind: AttendanceKind, on date: Date) throws {
        guard let existing = try entry(on: date) else {
            context.insert(AttendanceDay(day: calendar.startOfDay(for: date), status: .went, kind: kind))
            return
        }
        let previousKind = existing.status == .went ? existing.kind : nil
        existing.status = .went
        existing.kind = previousKind.map { $0.combined(with: kind) } ?? kind
        existing.isManual = false
    }

    /// Undoes `recordTraining` when the last logged session of `kind` on the
    /// day is deleted: "both" keeps the other kind, a single kind clears the
    /// day. Manual marks are left alone. The caller saves.
    func removeTraining(_ kind: AttendanceKind, on date: Date) throws {
        guard let existing = try entry(on: date), existing.hasLoggedTraining, let current = existing.kind else { return }
        switch (current, kind) {
        case (.both, .cardio):
            existing.kind = .lift
        case (.both, .lift):
            existing.kind = .cardio
        case let (stored, removed) where stored == removed:
            context.delete(existing)
        default:
            break
        }
    }

    /// Marks a past day or today as trained by hand, and saves. A manual
    /// mark is replaced; a day with a logged workout keeps it and gains the
    /// kind ("both" for cardio on a lift day).
    func markWent(_ kind: AttendanceKind, on date: Date, today: Date = .now) throws {
        try ensureMarkable(date, today: today)
        try context.saveChanges {
            guard let existing = try entry(on: date) else {
                context.insert(AttendanceDay(day: calendar.startOfDay(for: date), status: .went, kind: kind, isManual: true))
                return
            }
            if existing.hasLoggedTraining {
                existing.kind = (existing.kind ?? .lift).combined(with: kind)
            } else {
                existing.status = .went
                existing.kind = kind
                existing.isManual = true
            }
        }
    }

    /// Marks a past day or today as rest or skipped, and saves. Rest days
    /// never count as missed. A day with a logged workout can't be a rest day.
    func markRest(on date: Date, today: Date = .now) throws {
        try ensureMarkable(date, today: today)
        let existing = try entry(on: date)
        if existing?.hasLoggedTraining == true {
            throw AttendanceError.dayHasWorkout
        }
        try context.saveChanges {
            guard let existing else {
                context.insert(AttendanceDay(day: calendar.startOfDay(for: date), status: .rest, isManual: true))
                return
            }
            existing.status = .rest
            existing.kind = nil
            existing.isManual = true
        }
    }

    /// Removes a manual mark, and saves; the day reads from the plan again.
    /// A logged workout's day can't be cleared.
    func clearMark(on date: Date) throws {
        guard let existing = try entry(on: date) else { return }
        guard !existing.hasLoggedTraining else { throw AttendanceError.dayHasWorkout }
        try context.saveChanges {
            context.delete(existing)
        }
    }

    private func ensureMarkable(_ date: Date, today: Date) throws {
        guard calendar.startOfDay(for: date) <= calendar.startOfDay(for: today) else {
            throw AttendanceError.futureDay
        }
    }
}

extension AttendanceDay {
    /// Trained, and set by a finished workout rather than by hand.
    var hasLoggedTraining: Bool {
        status == .went && !isManual
    }
}
