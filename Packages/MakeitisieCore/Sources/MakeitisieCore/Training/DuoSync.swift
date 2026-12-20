import Foundation

/// How the partner's sets lined up with the user's rest in Duo mode.
///
/// The user's rest starts when the user logs a set, which is also when the
/// partner's set starts. When the partner's set is logged, the gap shows
/// whether the user had to wait ("Wait 0:40 more") or the partner ran past
/// the user's maximum rest.
public struct DuoSyncTally: Equatable, Sendable {
    /// One hand-over: the user's set, then the partner's.
    public struct Turn: Equatable, Sendable {
        /// When the user logged their set, starting their rest.
        public var myRestStartedAt: Date
        /// When the partner logged the set that followed.
        public var partnerFinishedAt: Date
        /// The user's rest range for that rest.
        public var range: RestRange

        public init(myRestStartedAt: Date, partnerFinishedAt: Date, range: RestRange) {
            self.myRestStartedAt = myRestStartedAt
            self.partnerFinishedAt = partnerFinishedAt
            self.range = range
        }
    }

    public enum Outcome: Equatable, Sendable {
        /// Done before the user's minimum rest: the user waited.
        case finishedEarly
        case inRange
        /// Still lifting past the user's maximum rest.
        case ranLong
    }

    public var finishedEarly: Int
    public var ranLong: Int
    /// Hand-overs that could be measured.
    public var measured: Int

    public init(finishedEarly: Int, ranLong: Int, measured: Int) {
        self.finishedEarly = finishedEarly
        self.ranLong = ranLong
        self.measured = measured
    }

    public static func make(_ turns: [Turn]) -> DuoSyncTally {
        let outcomes = turns.compactMap(outcome)
        return DuoSyncTally(
            finishedEarly: outcomes.filter { $0 == .finishedEarly }.count,
            ranLong: outcomes.filter { $0 == .ranLong }.count,
            measured: outcomes.count
        )
    }

    /// `nil` when the partner's set was logged before the user's (they went
    /// first) or after a break too long to be a rest.
    public static func outcome(of turn: Turn) -> Outcome? {
        let gap = turn.partnerFinishedAt.timeIntervalSince(turn.myRestStartedAt)
        guard gap > 0, gap <= RestMeasurement.maximumRest, turn.range.isValid else { return nil }
        switch turn.range.status(forRestSeconds: gap) {
        case .under: return .finishedEarly
        case .inRange: return .inRange
        case .over: return .ranLong
        }
    }
}
