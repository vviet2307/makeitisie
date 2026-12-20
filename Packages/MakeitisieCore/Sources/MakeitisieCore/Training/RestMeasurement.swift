import Foundation

/// Works out how long the user actually rested before a set.
///
/// Rest is the gap between the end of the previous set and the start of this
/// one. The end of a set is when it was logged. The start is exact when the
/// user tapped "Start set"; otherwise it is estimated from the rep count, which
/// is accurate enough to tell a 90-second rest from a 3-minute one.
public enum RestMeasurement {
    public struct Result: Equatable, Sendable {
        /// `nil` for the first set of a session, after a long break, or when
        /// sets were logged in quick succession after the fact.
        public var restBefore: TimeInterval?
        /// Only set when the set start was measured, never estimated.
        public var setDuration: TimeInterval?

        public init(restBefore: TimeInterval?, setDuration: TimeInterval?) {
            self.restBefore = restBefore
            self.setDuration = setDuration
        }
    }

    /// Typical time under tension plus re-racking, per rep.
    public static let estimatedSecondsPerRep: TimeInterval = 4
    public static let estimatedSetDurationRange: ClosedRange<TimeInterval> = 15...90
    /// Longer gaps are breaks (or forgotten logging), not rest.
    public static let maximumRest: TimeInterval = 15 * 60
    /// Shorter gaps mean several sets were logged at once after the fact.
    public static let minimumRest: TimeInterval = 10
    /// A measured set longer than this means "Start set" was tapped and forgotten.
    public static let maximumMeasuredSetDuration: TimeInterval = 10 * 60

    public static func estimatedSetDuration(reps: Int) -> TimeInterval {
        let raw = TimeInterval(Swift.max(reps, 0)) * estimatedSecondsPerRep
        return Swift.min(Swift.max(raw, estimatedSetDurationRange.lowerBound), estimatedSetDurationRange.upperBound)
    }

    /// - Parameters:
    ///   - completedAt: When the set was logged.
    ///   - reps: Reps performed, used to estimate the set's length.
    ///   - setStartedAt: When the user tapped "Start set", if they did.
    ///   - previousCompletedAt: When the user's previous set in the session was
    ///     logged; `nil` for the first set.
    public static func measure(
        completedAt: Date,
        reps: Int,
        setStartedAt: Date?,
        previousCompletedAt: Date?
    ) -> Result {
        let measuredStart = validStart(setStartedAt, completedAt: completedAt, previousCompletedAt: previousCompletedAt)
        let setStart = measuredStart ?? completedAt.addingTimeInterval(-estimatedSetDuration(reps: reps))
        let setDuration = measuredStart.map { completedAt.timeIntervalSince($0) }

        guard let previousCompletedAt else {
            return Result(restBefore: nil, setDuration: setDuration)
        }
        let rest = setStart.timeIntervalSince(previousCompletedAt)
        let isTrackable = rest >= minimumRest && rest <= maximumRest
        return Result(restBefore: isTrackable ? rest : nil, setDuration: setDuration)
    }

    private static func validStart(_ start: Date?, completedAt: Date, previousCompletedAt: Date?) -> Date? {
        guard let start, start <= completedAt else { return nil }
        if let previousCompletedAt, start < previousCompletedAt { return nil }
        guard completedAt.timeIntervalSince(start) <= maximumMeasuredSetDuration else { return nil }
        return start
    }
}
