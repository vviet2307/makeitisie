import Foundation

/// Duo mode: the training partner, and when their current set started.
public struct PartnerClock: Codable, Equatable, Sendable {
    public var name: String
    /// When the partner's set started; `nil` while it is the user's turn.
    public var setStartedAt: Date?

    public init(name: String, setStartedAt: Date? = nil) {
        self.name = name
        self.setStartedAt = setStartedAt
    }

    public var isLifting: Bool { setStartedAt != nil }
}

/// Everything the workout timer tracks: the user's rest or set and, in Duo
/// mode, the partner's set. Stored as one value so a relaunch restores both.
///
/// In Duo mode the turns alternate. Logging the user's set starts the user's
/// rest and the partner's set at the same moment, so the user's rest is the
/// partner's set plus the hand-over, measured for real. Logging the
/// partner's set hands the turn back while the user's rest keeps counting.
public struct WorkoutTimerState: Codable, Equatable, Sendable {
    public static let idle = WorkoutTimerState(phase: .idle)

    public var phase: WorkoutTimerPhase
    /// `nil` when training alone.
    public var partner: PartnerClock?

    public init(phase: WorkoutTimerPhase, partner: PartnerClock? = nil) {
        self.phase = phase
        self.partner = partner
    }

    /// The partner's turn while their set is timed; otherwise the user's.
    public var turn: Performer {
        partner?.isLifting == true ? .partner : .me
    }

    public func with(phase newPhase: WorkoutTimerPhase) -> WorkoutTimerState {
        var next = self
        next.phase = newPhase
        return next
    }

    /// Turns Duo timing on (the user's turn) or off.
    public func with(partnerNamed name: String?) -> WorkoutTimerState {
        var next = self
        next.partner = name.map { PartnerClock(name: $0, setStartedAt: partner?.setStartedAt) }
        return next
    }

    /// The user logged a set: rest toward the next one (`nil`: no timer
    /// after the last set), and in Duo mode the partner's set starts now.
    public func afterLoggingMySet(at date: Date, rest: RestTimer?) -> WorkoutTimerState {
        var next = self
        next.phase = rest.map(WorkoutTimerPhase.resting) ?? .idle
        next.partner?.setStartedAt = date
        return next
    }

    /// The partner logged their set: the user's turn, with the user's rest
    /// still counting.
    public func afterLoggingPartnerSet() -> WorkoutTimerState {
        var next = self
        next.partner?.setStartedAt = nil
        return next
    }

    /// "Start set": the user's set is timed from `date`, which also ends a
    /// partner set still being timed.
    public func startingMySet(at date: Date) -> WorkoutTimerState {
        var next = self
        next.phase = phase.startingSet(at: date)
        next.partner?.setStartedAt = nil
        return next
    }

    /// The big swap button: hands the turn over without logging anything.
    /// Handing it to the partner times their set from `date`.
    public func swappingTurn(at date: Date) -> WorkoutTimerState {
        guard var clock = partner else { return self }
        clock.setStartedAt = clock.isLifting ? nil : date
        var next = self
        next.partner = clock
        return next
    }

    /// Whether this state begins a new rest compared with `previous`.
    public func startsNewRest(after previous: WorkoutTimerState) -> Bool {
        phase.startsNewRest(after: previous.phase)
    }
}
