import Foundation

/// A rest countdown. Everything is derived from stored dates, so the timer is
/// correct after the app is suspended, killed or relaunched, and a Live
/// Activity can render the same values with `Text(timerInterval:)`.
public struct RestTimer: Codable, Equatable, Sendable {
    /// "+15 s" button step.
    public static let extensionStepSeconds = 15
    /// Extensions stop once the countdown target reaches this.
    public static let maximumTargetSeconds = 900

    public var startedAt: Date
    public var range: RestRange
    public var extraSeconds: Int
    public var exerciseName: String

    public init(startedAt: Date, range: RestRange, extraSeconds: Int = 0, exerciseName: String) {
        self.startedAt = startedAt
        self.range = range
        self.extraSeconds = extraSeconds
        self.exerciseName = exerciseName
    }

    /// Countdown target in seconds: the range target plus any "+15 s" taps.
    public var targetSeconds: Int { range.target + extraSeconds }

    public var targetEnd: Date {
        startedAt.addingTimeInterval(TimeInterval(targetSeconds))
    }

    public var canExtend: Bool {
        targetSeconds + Self.extensionStepSeconds <= Self.maximumTargetSeconds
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
}

/// What the workout timer is doing between and during sets.
public enum WorkoutTimerPhase: Codable, Equatable, Sendable {
    /// No timer: before the first set, or after the user closed the timer.
    case idle
    /// Counting rest after a logged set.
    case resting(RestTimer)
    /// The user tapped "Start set"; gives an exact set start and rest end.
    case inSet(startedAt: Date)

    public var restTimer: RestTimer? {
        if case let .resting(timer) = self { return timer }
        return nil
    }

    public var setStartedAt: Date? {
        if case let .inSet(startedAt) = self { return startedAt }
        return nil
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
