import Foundation

/// Spots a workout that was left running: finishing it "now" would record
/// hours that weren't training.
public enum WorkoutEnd {
    /// Longer than any rest worth calling part of the workout.
    public static let forgottenAfter: TimeInterval = 30 * 60

    /// When the workout really ended: its last logged set, once that set is
    /// at least 30 minutes old. `nil` when finishing now is right.
    public static func forgottenEnd(lastSetAt: Date?, now: Date) -> Date? {
        guard let lastSetAt, now.timeIntervalSince(lastSetAt) >= forgottenAfter else { return nil }
        return lastSetAt
    }
}
