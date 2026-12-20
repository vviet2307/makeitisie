import Foundation

/// One of the user's working sets, as the progression engine sees it.
public struct ProgressionSet: Equatable, Sendable {
    public var weightKg: Double
    public var targetReps: Int
    public var achievedReps: Int
    /// Reps in reserve; `nil` when not logged, which counts as "had reps left".
    public var rir: Int?
    /// Where the measured rest before the set landed; `nil` when no rest was
    /// measured (the first set of a workout, or after a long break).
    public var restStatus: RestStatus?

    public init(weightKg: Double, targetReps: Int, achievedReps: Int, rir: Int? = nil, restStatus: RestStatus? = nil) {
        self.weightKg = weightKg
        self.targetReps = targetReps
        self.achievedReps = achievedReps
        self.rir = rir
        self.restStatus = restStatus
    }

    /// Started after a rest shorter than the range minimum.
    public var followedShortRest: Bool {
        restStatus == .under
    }

    /// Missed its rep target right after a short rest: a rest problem, not a
    /// strength one, so it never counts toward a weight drop.
    public var isShortRestMiss: Bool {
        followedShortRest && achievedReps < targetReps
    }
}

/// One finished workout's working sets of an exercise, in set order.
public struct ProgressionSession: Equatable, Sendable {
    public var date: Date
    public var sets: [ProgressionSet]

    public init(date: Date, sets: [ProgressionSet]) {
        self.date = date
        self.sets = sets
    }
}

/// What the engine suggests for an exercise's next workout, why, and the set
/// rows to pre-fill.
public struct ProgressionSuggestion: Equatable, Sendable {
    public enum Action: String, CaseIterable, Sendable {
        /// ⬆️ Add load (or, unloaded, a harder variation).
        case increase
        /// ➡️ Same weight.
        case hold
        /// ⬇️ Less load.
        case decrease
        /// ⏱️ Same weight; the last misses came after short rests.
        case restLonger
    }

    public enum Reason: Equatable, Sendable {
        /// Every set reached the top of the range with reps in reserve.
        case reachedTop(range: RepRange, incrementKg: Double)
        /// The same, with no added load.
        case reachedTopUnloaded(repMax: Int)
        /// Every set reached the top, but at least one with no rep in reserve.
        case reachedTopAtFailure(repMax: Int)
        /// Every set done reached the top, but fewer sets than planned now.
        case reachedTopOnFewerSets(completed: Int, planned: Int, repMax: Int)
        /// Sets landed inside the range: add reps at the same weight.
        case insideRange(reps: [Int], range: RepRange)
        /// One workout under the range minimum after normal rests.
        case missedOnce(repMin: Int)
        /// Two workouts in a row under the range minimum after normal rests.
        case missedTwice(repMin: Int)
        /// The same with no added load to take off.
        case missedTwiceUnloaded(repMin: Int)
        /// Reps were missed right after rests under the range minimum.
        case shortRestMiss(restMin: Int)
    }

    public var action: Action
    public var reason: Reason
    /// The heaviest weight suggested for next time; the hint names it.
    public var weightKg: Double
    /// One pre-filled row per planned set.
    public var rows: [PrefilledSet]

    public init(action: Action, reason: Reason, weightKg: Double, rows: [PrefilledSet]) {
        self.action = action
        self.reason = reason
        self.weightKg = weightKg
        self.rows = rows
    }

    /// The tag and its one-line reason, in the user's unit.
    public func hint(unit: WeightUnit, locale: Locale = .current) -> ProgressionHint {
        ProgressionHint(action: action, title: title(unit: unit, locale: locale), reason: reasonText(unit: unit, locale: locale))
    }

    private func title(unit: WeightUnit, locale: Locale) -> String {
        let weight = WeightFormatter.string(fromKilograms: weightKg, unit: unit, locale: locale)
        switch reason {
        case .reachedTop: return "Increase to \(weight)"
        case .reachedTopUnloaded: return "Add weight or a harder variation"
        case .reachedTopAtFailure: return "Same weight, own these reps"
        case .reachedTopOnFewerSets: return "Same weight, finish every set"
        case .insideRange, .missedOnce: return "Same weight, aim for more reps"
        case .missedTwice: return "Drop to \(weight)"
        case .missedTwiceUnloaded: return "Try an easier variation"
        case .shortRestMiss: return ProgressionHint.restLongerTitle
        }
    }

    private func reasonText(unit: WeightUnit, locale: Locale) -> String {
        switch reason {
        case let .reachedTop(range, incrementKg):
            let increment = WeightFormatter.string(fromKilograms: incrementKg, unit: unit, locale: locale)
            return "Every set reached \(range.max) reps with reps in reserve. "
                + "Add \(increment) and restart at \(range.min) reps."
        case let .reachedTopUnloaded(repMax):
            return "Every set reached \(repMax) reps with no added weight. "
                + "Add a little weight or move to a harder variation."
        case let .reachedTopAtFailure(repMax):
            return "You reached \(repMax) reps with nothing left (RIR 0). "
                + "Repeat it with a rep to spare, then add weight."
        case let .reachedTopOnFewerSets(completed, planned, repMax):
            return "You did \(completed) of \(planned) sets at \(repMax) reps last time. "
                + "Reach the top on all \(planned) to move up."
        case let .insideRange(reps, range):
            let done = reps.map(String.init).joined(separator: ", ")
            return "Last time: \(done) reps in a range of \(range.formatted). "
                + "Add a rep per set; holding strength in a deficit is progress."
        case let .missedOnce(repMin):
            return "A set fell under \(repMin) reps after a normal rest. "
                + "Repeat the weight; a second miss in a row means a drop."
        case let .missedTwice(repMin):
            return "Under \(repMin) reps two workouts in a row. "
                + "Drop about 10% and build back up with good reps."
        case let .missedTwiceUnloaded(repMin):
            return "Under \(repMin) reps two workouts in a row with no added weight. "
                + "An easier variation or some assistance helps you build back up."
        case let .shortRestMiss(restMin):
            return "Missed reps after a short rest (under \(DurationFormatting.clock(restMin))). "
                + "Same weight; this miss doesn't count toward a drop."
        }
    }
}

/// The small tag on an exercise card ("⬆️ Increase to 62.5 kg") and the line
/// shown when it is tapped.
public struct ProgressionHint: Hashable, Sendable {
    public var action: ProgressionSuggestion.Action
    public var title: String
    public var reason: String

    public init(action: ProgressionSuggestion.Action, title: String, reason: String) {
        self.action = action
        self.title = title
        self.reason = reason
    }

    static let restLongerTitle = "Rest longer next set"

    /// Shown during a workout right after a set missed its target following
    /// a short rest.
    public static let restLongerNow = ProgressionHint(
        action: .restLonger,
        title: restLongerTitle,
        reason: "Missed reps after a short rest. Rest longer next set."
    )

    /// The live hint for an exercise during a workout: `restLongerNow` while
    /// its latest set (in completion order) is a short-rest miss, else `nil`.
    public static func live(after sets: [ProgressionSet]) -> ProgressionHint? {
        guard let latest = sets.last, latest.isShortRestMiss else { return nil }
        return restLongerNow
    }
}
