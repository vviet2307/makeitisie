import Foundation

/// What the rest timer Live Activity shows: its ActivityKit content state.
///
/// Built from the timer phase alone, so the app and the Live Activity buttons
/// produce identical content. Every time is an absolute date: the Lock Screen
/// counts down with `Text(timerInterval:)` and needs no updates in between.
public struct RestActivityState: Codable, Hashable, Sendable {
    public enum Mode: String, Codable, Hashable, Sendable {
        case resting
        case inSet
    }

    public var mode: Mode
    /// When the rest, or the set, started.
    public var startedAt: Date
    /// When the rest countdown reaches zero; equal to `startedAt` in a set.
    public var targetEnd: Date
    public var exerciseName: String?
    /// "Set 2 of 3 · 80 kg × 8"
    public var setDescription: String?
    /// Whether "+15 s" is still allowed.
    public var canExtend: Bool
    /// The exercise's rest range, for the green zone; `nil` in a set.
    public var range: RestRange?

    public init(
        mode: Mode,
        startedAt: Date,
        targetEnd: Date,
        exerciseName: String?,
        setDescription: String?,
        canExtend: Bool,
        range: RestRange?
    ) {
        self.mode = mode
        self.startedAt = startedAt
        self.targetEnd = targetEnd
        self.exerciseName = exerciseName
        self.setDescription = setDescription
        self.canExtend = canExtend
        self.range = range
    }

    /// `nil` when the timer is idle, meaning no Live Activity.
    public init?(phase: WorkoutTimerPhase, unit: WeightUnit, locale: Locale = .current) {
        switch phase {
        case .idle:
            return nil
        case let .resting(rest):
            self.init(
                mode: .resting,
                startedAt: rest.startedAt,
                targetEnd: rest.targetEnd,
                exerciseName: rest.exerciseName,
                setDescription: rest.nextSet?.description(unit: unit, locale: locale),
                canExtend: rest.canExtend,
                range: rest.range
            )
        case let .inSet(set):
            self.init(
                mode: .inSet,
                startedAt: set.startedAt,
                targetEnd: set.startedAt,
                exerciseName: set.exerciseName,
                setDescription: set.plan?.description(unit: unit, locale: locale),
                canExtend: false,
                range: nil
            )
        }
    }

    /// The rest countdown, never inverted, so it is always safe to pass to
    /// `Text(timerInterval:)` and `ProgressView(timerInterval:)`.
    public var countdown: ClosedRange<Date> {
        startedAt...Swift.max(startedAt, targetEnd)
    }

    /// When the content goes stale: the end of the rest countdown. ActivityKit
    /// redraws the activity as stale at that moment, without the app running,
    /// which is how the Lock Screen switches to its "rest over" look.
    public var staleDate: Date? {
        mode == .resting ? countdown.upperBound : nil
    }

    public func isPastTarget(at date: Date) -> Bool {
        mode == .resting && date >= countdown.upperBound
    }

    /// The rest range bar: progress from the rest start, with the range's
    /// green zone marked. `nil` in a set or for an invalid range.
    public var rangeBar: RestRangeBar? {
        guard mode == .resting, let range, range.isValid else { return nil }
        let targetSeconds = countdown.upperBound.timeIntervalSince(startedAt)
        let length = Swift.max(TimeInterval(range.max), targetSeconds)
        return RestRangeBar(
            end: startedAt.addingTimeInterval(length),
            greenStart: TimeInterval(range.min) / length,
            greenEnd: TimeInterval(range.max) / length,
            target: targetSeconds / length
        )
    }
}

/// A bar that fills from the rest start to `end`, with the rest range's
/// "good to go" zone and the countdown target marked as fractions of its
/// length. It ends at the range maximum, or later if "+15 s" pushed the
/// target past it.
public struct RestRangeBar: Equatable, Sendable {
    public var end: Date
    public var greenStart: Double
    public var greenEnd: Double
    public var target: Double

    public init(end: Date, greenStart: Double, greenEnd: Double, target: Double) {
        self.end = end
        self.greenStart = greenStart
        self.greenEnd = greenEnd
        self.target = target
    }
}
