import Foundation

/// A local notification about the current rest: at the target ("Time for
/// your next set") and, when the range maximum lies beyond it, a gentle
/// nudge at the maximum ("Rest is long"; in Duo mode, "Alex, time to wrap
/// up" while the partner is still lifting).
public struct RestAlert: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case target
        case longRest
        case partnerOverdue

        /// One pending notification per kind; a new rest replaces it.
        public var identifier: String { "rest-timer.\(rawValue)" }
    }

    /// Notification triggers need a delay greater than zero.
    public static let minimumDelay: TimeInterval = 1

    public var kind: Kind
    public var title: String
    public var body: String
    public var fireDate: Date

    public init(kind: Kind = .target, title: String, body: String, fireDate: Date) {
        self.kind = kind
        self.title = title
        self.body = body
        self.fireDate = fireDate
    }

    /// The target alert. `nil` unless resting with the target still ahead
    /// of `now`.
    public init?(phase: WorkoutTimerPhase, unit: WeightUnit, locale: Locale = .current, now: Date) {
        guard let rest = phase.restTimer, rest.targetEnd > now else { return nil }
        self.init(kind: .target, title: "Time for your next set", body: Self.nextSetText(rest, unit: unit, locale: locale), fireDate: rest.targetEnd)
    }

    /// The nudge at the range maximum. `nil` unless resting with the maximum
    /// still ahead of `now` and later than the countdown target (after
    /// "+15 s" past the maximum, the target alert already comes last).
    public static func longRest(
        state: WorkoutTimerState,
        unit: WeightUnit,
        locale: Locale = .current,
        now: Date
    ) -> RestAlert? {
        guard let rest = state.phase.restTimer, rest.range.max > rest.targetSeconds else { return nil }
        let fireDate = rest.startedAt.addingTimeInterval(TimeInterval(rest.range.max))
        guard fireDate > now else { return nil }

        if let partner = state.partner, partner.isLifting {
            return RestAlert(
                kind: .partnerOverdue,
                title: "\(partner.name), time to wrap up",
                body: "Your rest passed \(DurationFormatting.clock(rest.range.max)). Next: \(rest.exerciseName)",
                fireDate: fireDate
            )
        }
        return RestAlert(
            kind: .longRest,
            title: "Rest is long",
            body: "Start your next set: \(nextSetText(rest, unit: unit, locale: locale))",
            fireDate: fireDate
        )
    }

    /// Every alert due for `state`, earliest first.
    public static func alerts(
        for state: WorkoutTimerState,
        unit: WeightUnit,
        locale: Locale = .current,
        now: Date
    ) -> [RestAlert] {
        [
            RestAlert(phase: state.phase, unit: unit, locale: locale, now: now),
            longRest(state: state, unit: unit, locale: locale, now: now),
        ]
        .compactMap { $0 }
        .sorted { $0.fireDate < $1.fireDate }
    }

    /// Seconds from `now` until the alert, at least `minimumDelay`.
    public func delay(from now: Date) -> TimeInterval {
        Swift.max(Self.minimumDelay, fireDate.timeIntervalSince(now))
    }

    /// "Squat · Set 2 of 3 · 80 kg × 8"
    private static func nextSetText(_ rest: RestTimer, unit: WeightUnit, locale: Locale) -> String {
        [rest.exerciseName, rest.nextSet?.description(unit: unit, locale: locale)]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
