import Foundation
import MakeitisieCore
import SwiftData

/// Daily step count. One entry per calendar day (`day` is the start of day).
@Model
final class StepEntry {
    var day: Date = Date.now
    var steps: Int = 0
    var sourceRaw: String = DataSourceKind.manual.rawValue
    var updatedAt: Date = Date.now

    init(day: Date, steps: Int, source: DataSourceKind = .manual, updatedAt: Date = .now) {
        self.day = day
        self.steps = steps
        self.sourceRaw = source.rawValue
        self.updatedAt = updatedAt
    }

    var source: DataSourceKind {
        get { DataSourceKind(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }
}

/// A body-weight weigh-in. `BodyWeightRepository` keeps one per calendar
/// day (logging again replaces it); charts add a 7-day moving average.
@Model
final class BodyWeightEntry {
    var date: Date = Date.now
    var kg: Double = 0
    var sourceRaw: String = DataSourceKind.manual.rawValue

    init(date: Date, kg: Double, source: DataSourceKind = .manual) {
        self.date = date
        self.kg = kg
        self.sourceRaw = source.rawValue
    }

    var source: DataSourceKind {
        get { DataSourceKind(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }
}

/// Attendance for one calendar day (`day` is the start of day). Derived from
/// finished sessions, or set manually when a session wasn't logged.
@Model
final class AttendanceDay {
    var day: Date = Date.now
    var statusRaw: String = AttendanceStatus.went.rawValue
    /// Only meaningful when `status == .went`.
    var kindRaw: String?
    /// True when the user marked the day by hand.
    var isManual: Bool = false

    init(day: Date, status: AttendanceStatus, kind: AttendanceKind? = nil, isManual: Bool = false) {
        self.day = day
        self.statusRaw = status.rawValue
        self.kindRaw = kind?.rawValue
        self.isManual = isManual
    }

    var status: AttendanceStatus {
        get { AttendanceStatus(rawValue: statusRaw) ?? .went }
        set { statusRaw = newValue.rawValue }
    }

    var kind: AttendanceKind? {
        get { kindRaw.flatMap(AttendanceKind.init(rawValue:)) }
        set { kindRaw = newValue?.rawValue }
    }
}
