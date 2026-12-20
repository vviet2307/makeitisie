import Foundation
import MakeitisieCore
import SwiftData

enum BodyWeightError: LocalizedError, Equatable {
    case outOfRange(ClosedRange<Double>)
    case futureDay

    var errorDescription: String? {
        switch self {
        case let .outOfRange(range):
            "Body weight must be between \(Int(range.lowerBound)) and \(Int(range.upperBound)) kg."
        case .futureDay:
            "Weigh-ins can't be logged for a day that hasn't happened yet."
        }
    }
}

/// Where weigh-ins come from. The Progress screens only see this, so a
/// HealthKit-backed source can replace manual entry without touching them.
@MainActor
protocol BodyWeightSource: AnyObject {
    /// Every weigh-in, oldest first; at most one per day.
    func samples() throws -> [BodyWeightSample]
    /// Saves the weigh-in for `date`'s day, replacing one already there.
    func log(kilograms: Double, on date: Date) throws
    /// Removes the weigh-in on `date`'s day, if there is one.
    func delete(on date: Date) throws
}

/// Manual weigh-ins stored with SwiftData, one per calendar day.
@MainActor
final class BodyWeightRepository: BodyWeightSource {
    private let context: ModelContext
    private let calendar: Calendar
    private let now: () -> Date

    /// - Parameter now: The current time; tests pass a fixed clock.
    init(context: ModelContext, calendar: Calendar = .current, now: @escaping () -> Date = { Date.now }) {
        self.context = context
        self.calendar = calendar
        self.now = now
    }

    func samples() throws -> [BodyWeightSample] {
        let descriptor = FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date)])
        var latestByDay: [Date: BodyWeightEntry] = [:]
        for entry in try context.fetch(descriptor) {
            // Sorted oldest first, so a later weigh-in on the same day wins.
            latestByDay[calendar.startOfDay(for: entry.date)] = entry
        }
        return latestByDay.values
            .map { BodyWeightSample(date: $0.date, kg: $0.kg) }
            .sorted { $0.date < $1.date }
    }

    func log(kilograms: Double, on date: Date) throws {
        guard BodyWeightRules.isValid(kilograms) else {
            throw BodyWeightError.outOfRange(BodyWeightRules.validKilograms)
        }
        guard calendar.startOfDay(for: date) <= calendar.startOfDay(for: now()) else {
            throw BodyWeightError.futureDay
        }
        try context.saveChanges {
            let existing = try entries(on: date)
            if let first = existing.first {
                first.date = date
                first.kg = kilograms
                first.source = .manual
                for duplicate in existing.dropFirst() {
                    context.delete(duplicate)
                }
            } else {
                context.insert(BodyWeightEntry(date: date, kg: kilograms, source: .manual))
            }
        }
    }

    func delete(on date: Date) throws {
        let existing = try entries(on: date)
        guard !existing.isEmpty else { return }
        try context.saveChanges {
            for entry in existing {
                context.delete(entry)
            }
        }
    }

    private func entries(on date: Date) throws -> [BodyWeightEntry] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let descriptor = FetchDescriptor<BodyWeightEntry>(
            predicate: #Predicate<BodyWeightEntry> { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date)]
        )
        return try context.fetch(descriptor)
    }
}
