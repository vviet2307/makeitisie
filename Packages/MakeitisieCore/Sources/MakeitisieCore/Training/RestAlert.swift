import Foundation

/// The local notification that fires when a rest reaches its target.
public struct RestAlert: Equatable, Sendable {
    /// Notification triggers need a delay greater than zero.
    public static let minimumDelay: TimeInterval = 1

    public var title: String
    public var body: String
    public var fireDate: Date

    public init(title: String, body: String, fireDate: Date) {
        self.title = title
        self.body = body
        self.fireDate = fireDate
    }

    /// `nil` unless resting with the target still ahead of `now`.
    public init?(phase: WorkoutTimerPhase, unit: WeightUnit, locale: Locale = .current, now: Date) {
        guard let rest = phase.restTimer, rest.targetEnd > now else { return nil }
        let body = [rest.exerciseName, rest.nextSet?.description(unit: unit, locale: locale)]
            .compactMap { $0 }
            .joined(separator: " · ")
        self.init(title: "Time for your next set", body: body, fireDate: rest.targetEnd)
    }

    /// Seconds from `now` until the alert, at least `minimumDelay`.
    public func delay(from now: Date) -> TimeInterval {
        Swift.max(Self.minimumDelay, fireDate.timeIntervalSince(now))
    }
}
