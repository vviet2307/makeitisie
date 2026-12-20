import Foundation

/// A rest countdown. Everything is derived from stored dates, so the timer is
/// correct after the app is suspended, killed or relaunched, and a Live
/// Activity can render the same values with `Text(timerInterval:)`.
public struct RestTimer: Codable, Equatable, Sendable {
    /// "+15 s" / "−15 s" button step.
    public static let extensionStepSeconds = 15
    /// Extensions stop once the countdown target reaches this.
    public static let maximumTargetSeconds = 900
    /// "−15 s" stops once the countdown target reaches this.
    public static let minimumTargetSeconds = 15

    public var startedAt: Date
    public var range: RestRange
    /// Seconds added with "+15 s" (positive) or removed with "−15 s" (negative).
    public var extraSeconds: Int
    /// The exercise of the set this rest leads into.
    public var exerciseName: String
    /// That set's position and load; `nil` if it is unknown.
    public var nextSet: SetPlan?

    public init(
        startedAt: Date,
        range: RestRange,
        extraSeconds: Int = 0,
        exerciseName: String,
        nextSet: SetPlan? = nil
    ) {
        self.startedAt = startedAt
        self.range = range
        self.extraSeconds = extraSeconds
        self.exerciseName = exerciseName
        self.nextSet = nextSet
    }

    /// Countdown target in seconds: the range target plus any "+15 s" taps.
    public var targetSeconds: Int { range.target + extraSeconds }

    public var targetEnd: Date {
        startedAt.addingTimeInterval(TimeInterval(targetSeconds))
    }

    public var canExtend: Bool {
        targetSeconds + Self.extensionStepSeconds <= Self.maximumTargetSeconds
    }

    public var canShorten: Bool {
        targetSeconds - Self.extensionStepSeconds >= Self.minimumTargetSeconds
    }

    public func elapsed(at date: Date) -> TimeInterval {
        Swift.max(0, date.timeIntervalSince(startedAt))
    }

    /// Seconds left until the target; negative once the target has passed.
    public func remaining(at date: Date) -> TimeInterval {
        targetEnd.timeIntervalSince(date)
    }

    /// Colour state: red before the range minimum, green inside the range,
    /// orange past the maximum. Extensions move the countdown, not the range.
    public func status(at date: Date) -> RestStatus {
        range.status(forRestSeconds: elapsed(at: date))
    }

    public func isPastTarget(at date: Date) -> Bool {
        date >= targetEnd
    }

    /// Adds 15 seconds to the countdown, up to `maximumTargetSeconds`.
    public mutating func extend() {
        guard canExtend else { return }
        extraSeconds += Self.extensionStepSeconds
    }

    /// Takes 15 seconds off the countdown, down to `minimumTargetSeconds`.
    /// Like "+15 s", it moves the countdown, not the range.
    public mutating func shorten() {
        guard canShorten else { return }
        extraSeconds -= Self.extensionStepSeconds
    }
}

/// A set being timed after "Start set" (or "Skip rest" on the Lock Screen).
public struct SetTimer: Codable, Equatable, Sendable {
    public var startedAt: Date
    /// Carried over from the rest that led into the set; `nil` when the set
    /// was started without one.
    public var exerciseName: String?
    public var plan: SetPlan?

    public init(startedAt: Date, exerciseName: String? = nil, plan: SetPlan? = nil) {
        self.startedAt = startedAt
        self.exerciseName = exerciseName
        self.plan = plan
    }
}

/// What the workout timer is doing between and during sets.
public enum WorkoutTimerPhase: Codable, Equatable, Sendable {
    /// No timer: before the first set, or after the user closed the timer.
    case idle
    /// Counting rest after a logged set.
    case resting(RestTimer)
    /// The user tapped "Start set"; gives an exact set start and rest end.
    case inSet(SetTimer)

    public var restTimer: RestTimer? {
        if case let .resting(timer) = self { return timer }
        return nil
    }

    public var setTimer: SetTimer? {
        if case let .inSet(timer) = self { return timer }
        return nil
    }

    public var setStartedAt: Date? {
        setTimer?.startedAt
    }

    /// Ends any rest and times a set from `date`, keeping what the set is.
    public func startingSet(at date: Date) -> WorkoutTimerPhase {
        switch self {
        case .idle:
            .inSet(SetTimer(startedAt: date))
        case let .resting(rest):
            .inSet(SetTimer(startedAt: date, exerciseName: rest.exerciseName, plan: rest.nextSet))
        case let .inSet(set):
            .inSet(SetTimer(startedAt: date, exerciseName: set.exerciseName, plan: set.plan))
        }
    }

    /// Whether moving from `previous` to this phase begins a new rest (as
    /// opposed to extending or editing the current one). New rests start a
    /// Live Activity; changes to the same rest only update it.
    public func startsNewRest(after previous: WorkoutTimerPhase) -> Bool {
        guard let rest = restTimer else { return false }
        return previous.restTimer?.startedAt != rest.startedAt
    }
}

extension TimeInterval {
    /// "1:15" counting down, "+0:12" once past zero. For rest countdowns.
    public var countdownClock: String {
        self >= 0
            ? DurationFormatting.clock(rounded(.up))
            : "+" + DurationFormatting.clock((-self).rounded(.down))
    }
}
