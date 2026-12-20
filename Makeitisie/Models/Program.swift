import Foundation
import SwiftData

/// A training program: an ordered rotation of training days.
///
/// SwiftData to-many relationships are unordered, so `ProgramDay.order` holds
/// the sequence; always read days through `orderedDays`.
@Model
final class Program {
    var name: String = ""
    var notes: String?
    var isActive: Bool = false
    /// Index (into `orderedDays`) of the day to train next. Advanced when a
    /// workout is finished.
    var nextDayIndex: Int = 0
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \ProgramDay.program)
    var days: [ProgramDay] = []

    init(name: String, notes: String? = nil, isActive: Bool = false, createdAt: Date = .now) {
        self.name = name
        self.notes = notes
        self.isActive = isActive
        self.createdAt = createdAt
    }

    var orderedDays: [ProgramDay] {
        days.sorted { $0.order < $1.order }
    }

    /// The day to train next, wrapping around the rotation.
    var nextDay: ProgramDay? {
        let ordered = orderedDays
        guard !ordered.isEmpty else { return nil }
        let index = ((nextDayIndex % ordered.count) + ordered.count) % ordered.count
        return ordered[index]
    }

    var exerciseCount: Int {
        days.reduce(0) { $0 + $1.exercises.count }
    }
}
