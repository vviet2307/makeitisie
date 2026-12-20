import Foundation
import MakeitisieCore
import SwiftData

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
}
