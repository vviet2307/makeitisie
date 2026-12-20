import Foundation

/// Everything the engine needs about one exercise.
public struct ProgressionInput: Equatable, Sendable {
    public var repRange: RepRange
    public var restRange: RestRange
    public var loadIncrementKg: Double
    /// Sets planned for the next workout; the suggestion has one row each.
    public var plannedSetCount: Int
    /// Finished workouts with the exercise, newest first, the user's working
    /// sets only (no warm-ups, no partner sets).
    public var sessions: [ProgressionSession]

    public init(
        repRange: RepRange,
        restRange: RestRange,
        loadIncrementKg: Double,
        plannedSetCount: Int,
        sessions: [ProgressionSession]
    ) {
        self.repRange = repRange
        self.restRange = restRange
        self.loadIncrementKg = loadIncrementKg
        self.plannedSetCount = plannedSetCount
        self.sessions = sessions
    }
}

/// Rest-aware double progression, suited to training in a calorie deficit.
///
/// Rules, applied to the most recent workout first:
/// 1. **Drop** about 10% (rounded to the load increment) when the bottom of
///    the rep range was missed after normal rests in the last two workouts
///    that tell anything about strength.
/// 2. **Same weight** after a single such miss.
/// 3. **Rest longer** when the last workout missed rep targets right after
///    rests under the range minimum; those misses never count toward a drop.
/// 4. **Increase** by the load increment, back to the bottom of the range,
///    when every planned set reached the top with reps in reserve (or no RIR
///    logged).
/// 5. Otherwise **same weight, one more rep per set**.
///
/// A workout whose sets all followed short rests tells nothing about
/// strength: it neither counts as a miss nor breaks a run of misses.
public enum ProgressionEngine {
    /// A drop takes off about this share of the load.
    public static let deloadFactor = 0.9
    /// Workouts in a row under the range minimum before a drop.
    public static let missesBeforeDrop = 2
    /// Only the most recent workouts count.
    public static let sessionWindow = 6

    private static let tolerance = 1e-6

    /// `nil` without usable history or with an invalid plan; the caller then
    /// falls back to repeating the last performance.
    public static func suggest(_ input: ProgressionInput) -> ProgressionSuggestion? {
        let range = input.repRange
        guard range.isValid, input.plannedSetCount > 0,
              input.loadIncrementKg.isFinite, input.loadIncrementKg > 0 else { return nil }

        let sessions = input.sessions
            .prefix(sessionWindow)
            .map(usable)
            .filter { !$0.sets.isEmpty }
        guard let last = sessions.first else { return nil }

        let context = Context(input: input, last: last)
        return decide(context, verdicts: sessions.map { verdict(of: $0, repMin: range.min) })
    }

    /// −10%, rounded to the nearest multiple of the load increment (what the
    /// plates allow) and always at least one increment lighter. Never negative.
    public static func deloadWeight(from weightKg: Double, incrementKg: Double) -> Double {
        guard weightKg.isFinite, weightKg > 0 else { return 0 }
        guard incrementKg.isFinite, incrementKg > 0 else { return weightKg * deloadFactor }
        let rounded = (weightKg * deloadFactor / incrementKg).rounded() * incrementKg
        let dropped = rounded < weightKg - tolerance ? rounded : weightKg - incrementKg
        return Swift.max(0, dropped)
    }

    // MARK: - Decision

    /// What one workout says about strength.
    enum Verdict: Equatable {
        /// Every set followed a short rest.
        case noEvidence
        /// Every set after a normal rest reached the range minimum.
        case held
        /// A set after a normal rest fell under the range minimum.
        case missed
    }

    static func verdict(of session: ProgressionSession, repMin: Int) -> Verdict {
        let fair = session.sets.filter { !$0.followedShortRest }
        guard !fair.isEmpty else { return .noEvidence }
        return fair.contains { $0.achievedReps < repMin } ? .missed : .held
    }

    private struct Context {
        let input: ProgressionInput
        let last: ProgressionSession
        /// The heaviest weight of the last workout.
        let workingWeight: Double

        init(input: ProgressionInput, last: ProgressionSession) {
            self.input = input
            self.last = last
            self.workingWeight = last.sets.map(\.weightKg).max() ?? 0
        }

        var range: RepRange { input.repRange }
        var increment: Double { input.loadIncrementKg }
        var isUnloaded: Bool { workingWeight <= ProgressionEngine.tolerance }
    }

    /// How each planned row is derived from the matching set last time.
    private enum RowPlan {
        case addLoad
        case deload
        case resetUnloaded
        case addRep
        case repeatReps
        case repeatTargets
    }

    private static func decide(_ context: Context, verdicts: [Verdict]) -> ProgressionSuggestion {
        let range = context.range
        let sets = context.last.sets

        if verdicts.first == .missed {
            let evidence = verdicts.filter { $0 != .noEvidence }.prefix(missesBeforeDrop)
            let missedTwice = evidence.count == missesBeforeDrop && evidence.allSatisfy { $0 == .missed }
            guard missedTwice else {
                return make(.hold, .missedOnce(repMin: range.min), rows: .addRep, context)
            }
            if context.isUnloaded {
                return make(.decrease, .missedTwiceUnloaded(repMin: range.min), rows: .resetUnloaded, context)
            }
            return make(.decrease, .missedTwice(repMin: range.min), rows: .deload, context)
        }

        if sets.contains(where: \.isShortRestMiss) {
            return make(.restLonger, .shortRestMiss(restMin: context.input.restRange.min), rows: .repeatTargets, context)
        }

        if sets.allSatisfy({ $0.achievedReps >= range.max }) {
            if sets.count < context.input.plannedSetCount {
                let reason = ProgressionSuggestion.Reason.reachedTopOnFewerSets(
                    completed: sets.count,
                    planned: context.input.plannedSetCount,
                    repMax: range.max
                )
                return make(.hold, reason, rows: .repeatReps, context)
            }
            if sets.contains(where: { $0.rir == 0 }) {
                return make(.hold, .reachedTopAtFailure(repMax: range.max), rows: .repeatReps, context)
            }
            if context.isUnloaded {
                return make(.increase, .reachedTopUnloaded(repMax: range.max), rows: .repeatReps, context)
            }
            return make(.increase, .reachedTop(range: range, incrementKg: context.increment), rows: .addLoad, context)
        }

        return make(.hold, .insideRange(reps: sets.map(\.achievedReps), range: range), rows: .addRep, context)
    }

    private static func make(
        _ action: ProgressionSuggestion.Action,
        _ reason: ProgressionSuggestion.Reason,
        rows plan: RowPlan,
        _ context: Context
    ) -> ProgressionSuggestion {
        let rows = (0..<context.input.plannedSetCount).map { index in
            row(plan, from: source(at: index, in: context.last.sets), context)
        }
        return ProgressionSuggestion(
            action: action,
            reason: reason,
            weightKg: headlineWeight(plan, context),
            rows: rows
        )
    }

    /// Set *n* follows last time's set *n*, or its final set when there were
    /// fewer. Callers guarantee `sets` is not empty.
    private static func source(at index: Int, in sets: [ProgressionSet]) -> ProgressionSet {
        index < sets.count ? sets[index] : sets[sets.count - 1]
    }

    private static func row(_ plan: RowPlan, from source: ProgressionSet, _ context: Context) -> PrefilledSet {
        let range = context.range
        // A stray unloaded set in a loaded exercise takes the working weight.
        let load = source.weightKg > tolerance ? source.weightKg : context.workingWeight
        switch plan {
        case .addLoad:
            return PrefilledSet(weightKg: capped(load + context.increment), targetReps: range.min)
        case .deload:
            return PrefilledSet(weightKg: deloadWeight(from: load, incrementKg: context.increment), targetReps: range.min)
        case .resetUnloaded:
            return PrefilledSet(weightKg: 0, targetReps: range.min)
        case .addRep:
            return PrefilledSet(weightKg: source.weightKg, targetReps: clamp(source.achievedReps + 1, to: range))
        case .repeatReps:
            return PrefilledSet(weightKg: source.weightKg, targetReps: clamp(source.achievedReps, to: range))
        case .repeatTargets:
            return PrefilledSet(weightKg: source.weightKg, targetReps: clamp(source.targetReps, to: range))
        }
    }

    private static func headlineWeight(_ plan: RowPlan, _ context: Context) -> Double {
        switch plan {
        case .addLoad: capped(context.workingWeight + context.increment)
        case .deload: deloadWeight(from: context.workingWeight, incrementKg: context.increment)
        case .resetUnloaded: 0
        case .addRep, .repeatReps, .repeatTargets: context.workingWeight
        }
    }

    // MARK: - Helpers

    /// Drops sets that can't be judged (negative or non-finite values).
    private static func usable(_ session: ProgressionSession) -> ProgressionSession {
        ProgressionSession(
            date: session.date,
            sets: session.sets.filter {
                $0.weightKg.isFinite && $0.weightKg >= 0 && $0.achievedReps >= 0 && $0.targetReps >= 0
            }
        )
    }

    private static func capped(_ weightKg: Double) -> Double {
        Swift.min(weightKg, WeightStepper.maximumKilograms)
    }

    private static func clamp(_ reps: Int, to range: RepRange) -> Int {
        Swift.min(Swift.max(reps, range.min), range.max)
    }
}
