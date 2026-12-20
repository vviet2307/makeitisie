import Foundation

/// What happened on a calendar day, for the attendance tracker.
public enum AttendanceStatus: String, CaseIterable, Codable, Sendable {
    case went
    case rest
    case missed
}

/// What kind of training a "went" day contained.
public enum AttendanceKind: String, CaseIterable, Codable, Sendable {
    case lift
    case cardio
    case both

    /// Combining a lift day with a cardio session yields `.both`.
    public func combined(with other: AttendanceKind) -> AttendanceKind {
        self == other ? self : .both
    }
}
