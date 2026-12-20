import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Progression engine")
struct ProgressionEngineTests {
    private let range = RepRange(min: 8, max: 12)
    /// 2:00–4:00, target 3:00.
    private let rest = RestRange(min: 120, target: 180, max: 240)
    private let day0 = Date(timeIntervalSinceReferenceDate: 5_000_000)
    private let english = Locale(identifier: "en_US")

    private func set(
        _ weight: Double,
        _ reps: Int,
        target: Int = 8,
        rir: Int? = nil,
        rest status: RestStatus? = .inRange
    ) -> ProgressionSet {
        ProgressionSet(weightKg: weight, targetReps: target, achievedReps: reps, rir: rir, restStatus: status)
    }

    /// Workouts newest first; each inner array is one workout's sets.
    private func suggest(
        _ sessions: [[ProgressionSet]],
        planned: Int = 3,
        increment: Double = 2.5
    ) -> ProgressionSuggestion? {
        let history = sessions.enumerated().map { index, sets in
            ProgressionSession(date: day0.addingTimeInterval(-Double(index) * 86_400), sets: sets)
        }
        return ProgressionEngine.suggest(ProgressionInput(
            repRange: range,
            restRange: rest,
            loadIncrementKg: increment,
            plannedSetCount: planned,
            sessions: history
        ))
    }

    // MARK: Increase

    @Test("Every set at the top with reps in reserve: add the increment, back to the bottom")
    func increase() throws {
        let suggestion = try #require(suggest([[set(60, 12), set(60, 12, rir: 1), set(60, 12, rir: 3)]]))
        #expect(suggestion.action == .increase)
        #expect(suggestion.weightKg == 62.5)
        #expect(suggestion.rows == Array(repeating: PrefilledSet(weightKg: 62.5, targetReps: 8), count: 3))
        #expect(suggestion.reason == .reachedTop(range: range, incrementKg: 2.5))

        let hint = suggestion.hint(unit: .kg, locale: english)
        #expect(hint.action == .increase)
        #expect(hint.title == "Increase to 62.5 kg")
        #expect(hint.reason == "Every set reached 12 reps with reps in reserve. Add 2.5 kg and restart at 8 reps.")
    }

    @Test("Each set keeps its own weight plus the increment")
    func increaseKeepsSetStructure() throws {
        let suggestion = try #require(suggest([[set(60, 12), set(57.5, 13)]], planned: 2, increment: 1.25))
        #expect(suggestion.rows == [PrefilledSet(weightKg: 61.25, targetReps: 8), PrefilledSet(weightKg: 58.75, targetReps: 8)])
        #expect(suggestion.weightKg == 61.25)
    }

    @Test("Extra planned rows follow the last set of last time")
    func extraRowsCopyLastSet() throws {
        let suggestion = try #require(suggest([[set(60, 10), set(57.5, 9)]], planned: 3))
        #expect(suggestion.rows == [
            PrefilledSet(weightKg: 60, targetReps: 11),
            PrefilledSet(weightKg: 57.5, targetReps: 10),
            PrefilledSet(weightKg: 57.5, targetReps: 10),
        ])
    }

    @Test("RIR 0 at the top holds the weight")
    func topAtFailureHolds() throws {
        let suggestion = try #require(suggest([[set(60, 12), set(60, 12, rir: 0), set(60, 12)]]))
        #expect(suggestion.action == .hold)
        #expect(suggestion.reason == .reachedTopAtFailure(repMax: 12))
        #expect(suggestion.rows.map(\.weightKg) == [60, 60, 60])
        #expect(suggestion.rows.map(\.targetReps) == [12, 12, 12])
        #expect(suggestion.hint(unit: .kg, locale: english).title == "Same weight, own these reps")
    }

    @Test("Reaching the top on fewer sets than planned holds the weight")
    func fewerSetsHold() throws {
        let suggestion = try #require(suggest([[set(60, 12)]], planned: 3))
        #expect(suggestion.action == .hold)
        #expect(suggestion.reason == .reachedTopOnFewerSets(completed: 1, planned: 3, repMax: 12))
        #expect(suggestion.rows == Array(repeating: PrefilledSet(weightKg: 60, targetReps: 12), count: 3))
        #expect(suggestion.hint(unit: .kg, locale: english).reason
            == "You did 1 of 3 sets at 12 reps last time. Reach the top on all 3 to move up.")
    }

    @Test("Unloaded at the top: add weight or a harder variation, flagged as an increase")
    func unloadedTop() throws {
        let suggestion = try #require(suggest([[set(0, 12), set(0, 14), set(0, 12)]]))
        #expect(suggestion.action == .increase)
        #expect(suggestion.reason == .reachedTopUnloaded(repMax: 12))
        #expect(suggestion.weightKg == 0)
        #expect(suggestion.rows == Array(repeating: PrefilledSet(weightKg: 0, targetReps: 12), count: 3))
        #expect(suggestion.hint(unit: .kg, locale: english).title == "Add weight or a harder variation")
    }

    @Test("The increase never passes the logging limit")
    func increaseCapped() throws {
        let suggestion = try #require(suggest([[set(999, 12), set(999, 12), set(999, 12)]], increment: 5))
        #expect(suggestion.weightKg == WeightStepper.maximumKilograms)
        #expect(suggestion.rows.allSatisfy { $0.weightKg == WeightStepper.maximumKilograms })
    }

    // MARK: Hold

    @Test("Inside the range: same weight, one more rep per set, capped at the top")
    func insideRange() throws {
        let suggestion = try #require(suggest([[set(60, 12), set(60, 10), set(60, 9)]]))
        #expect(suggestion.action == .hold)
        #expect(suggestion.weightKg == 60)
        #expect(suggestion.rows.map(\.targetReps) == [12, 11, 10])
        #expect(suggestion.rows.map(\.weightKg) == [60, 60, 60])

        let hint = suggestion.hint(unit: .kg, locale: english)
        #expect(hint.title == "Same weight, aim for more reps")
        #expect(hint.reason == "Last time: 12, 10, 9 reps in a range of 8–12. "
            + "Add a rep per set; holding strength in a deficit is progress.")
    }

    @Test("One miss under the minimum holds the weight")
    func missedOnce() throws {
        let suggestion = try #require(suggest([
            [set(60, 9), set(60, 8), set(60, 6)],
            [set(60, 10), set(60, 9), set(60, 9)],
        ]))
        #expect(suggestion.action == .hold)
        #expect(suggestion.reason == .missedOnce(repMin: 8))
        #expect(suggestion.rows.map(\.targetReps) == [10, 9, 8])
        #expect(suggestion.hint(unit: .kg, locale: english).title == "Same weight, aim for more reps")
    }

    // MARK: Drop

    @Test("Two workouts in a row under the minimum drop about 10%, rounded to the plates")
    func missedTwice() throws {
        let suggestion = try #require(suggest([
            [set(60, 7), set(60, 6), set(60, 6)],
            [set(60, 8), set(60, 7), set(60, 7)],
        ]))
        #expect(suggestion.action == .decrease)
        #expect(suggestion.reason == .missedTwice(repMin: 8))
        // 54 kg is not loadable with 2.5 kg steps; 55 kg is the nearest.
        #expect(suggestion.weightKg == 55)
        #expect(suggestion.rows == Array(repeating: PrefilledSet(weightKg: 55, targetReps: 8), count: 3))
        #expect(suggestion.hint(unit: .kg, locale: english).title == "Drop to 55 kg")
    }

    @Test("Deload weights round to the increment and always drop at least one step")
    func deloadRounding() {
        #expect(ProgressionEngine.deloadWeight(from: 60, incrementKg: 2.5) == 55)
        #expect(ProgressionEngine.deloadWeight(from: 60, incrementKg: 1) == 54)
        #expect(ProgressionEngine.deloadWeight(from: 100, incrementKg: 5) == 90)
        #expect(ProgressionEngine.deloadWeight(from: 20, incrementKg: 2.5) == 17.5)
        #expect(ProgressionEngine.deloadWeight(from: 10, incrementKg: 2.5) == 7.5)
        #expect(ProgressionEngine.deloadWeight(from: 2.5, incrementKg: 2.5) == 0)
        #expect(ProgressionEngine.deloadWeight(from: 0, incrementKg: 2.5) == 0)
        #expect(ProgressionEngine.deloadWeight(from: .nan, incrementKg: 2.5) == 0)
    }

    @Test("Unloaded misses twice in a row suggest an easier variation")
    func unloadedMissedTwice() throws {
        let suggestion = try #require(suggest([[set(0, 5)], [set(0, 6)]], planned: 2))
        #expect(suggestion.action == .decrease)
        #expect(suggestion.reason == .missedTwiceUnloaded(repMin: 8))
        #expect(suggestion.rows == Array(repeating: PrefilledSet(weightKg: 0, targetReps: 8), count: 2))
        #expect(suggestion.hint(unit: .kg, locale: english).title == "Try an easier variation")
    }

    @Test("A held workout between two misses resets the run")
    func heldWorkoutResets() throws {
        let suggestion = try #require(suggest([
            [set(60, 7)],
            [set(60, 9)],
            [set(60, 6)],
        ], planned: 1))
        #expect(suggestion.action == .hold)
        #expect(suggestion.reason == .missedOnce(repMin: 8))
    }

    @Test("Workouts older than the window are ignored")
    func windowLimitsHistory() throws {
        let fine = [set(60, 9)]
        let missed = [set(60, 6)]
        let sessions = [missed] + Array(repeating: [ProgressionSet](), count: ProgressionEngine.sessionWindow - 1) + [missed]
        let suggestion = try #require(suggest(sessions, planned: 1))
        #expect(suggestion.reason == .missedOnce(repMin: 8))
        #expect(suggest([missed, fine], planned: 1)?.reason == .missedOnce(repMin: 8))
    }

    // MARK: Rest-caused misses

    @Test("Missing the target after a short rest: rest longer, same weight and targets, no drop")
    func shortRestMiss() throws {
        let suggestion = try #require(suggest([
            [set(60, 10, target: 10), set(60, 7, target: 10, rest: .under), set(60, 9, target: 9)],
        ]))
        #expect(suggestion.action == .restLonger)
        #expect(suggestion.reason == .shortRestMiss(restMin: 120))
        #expect(suggestion.rows == [
            PrefilledSet(weightKg: 60, targetReps: 10),
            PrefilledSet(weightKg: 60, targetReps: 10),
            PrefilledSet(weightKg: 60, targetReps: 9),
        ])
        let hint = suggestion.hint(unit: .kg, locale: english)
        #expect(hint.title == "Rest longer next set")
        #expect(hint.reason == "Missed reps after a short rest (under 2:00). Same weight; this miss doesn't count toward a drop.")
    }

    @Test("Short-rest misses never count toward a drop")
    func shortRestMissesDontDrop() throws {
        let shortRestMisses = [set(60, 9), set(60, 6, rest: .under), set(60, 5, rest: .under)]
        let strengthMiss = [set(60, 9), set(60, 7), set(60, 8)]

        let afterStrengthMiss = try #require(suggest([shortRestMisses, strengthMiss]))
        #expect(afterStrengthMiss.action == .restLonger)

        let beforeStrengthMiss = try #require(suggest([strengthMiss, shortRestMisses]))
        #expect(beforeStrengthMiss.action == .hold)
        #expect(beforeStrengthMiss.reason == .missedOnce(repMin: 8))
    }

    @Test("A workout with only short rests tells nothing about strength and doesn't break a run of misses")
    func noEvidenceSkipped() throws {
        let allShort = [set(60, 7, rest: .under), set(60, 6, rest: .under)]
        let strengthMiss = [set(60, 9), set(60, 7)]

        #expect(ProgressionEngine.verdict(of: ProgressionSession(date: day0, sets: allShort), repMin: 8) == .noEvidence)
        let suggestion = try #require(suggest([strengthMiss, allShort, strengthMiss], planned: 2))
        #expect(suggestion.action == .decrease)
        #expect(suggestion.weightKg == 55)
    }

    @Test("The live hint appears while the latest set is a short-rest miss")
    func liveHint() {
        let fine = set(60, 10, target: 10)
        let shortMiss = set(60, 8, target: 10, rest: .under)
        let shortButMade = set(60, 10, target: 10, rest: .under)

        #expect(ProgressionHint.live(after: []) == nil)
        #expect(ProgressionHint.live(after: [fine]) == nil)
        #expect(ProgressionHint.live(after: [fine, shortMiss]) == .restLongerNow)
        #expect(ProgressionHint.live(after: [shortMiss, fine]) == nil)
        #expect(ProgressionHint.live(after: [shortButMade]) == nil)
        #expect(ProgressionHint.restLongerNow.reason == "Missed reps after a short rest. Rest longer next set.")
        #expect(ProgressionHint.restLongerNow.action == .restLonger)
    }

    // MARK: Guards

    @Test("No suggestion without usable history or with an invalid plan")
    func invalidInput() {
        #expect(suggest([]) == nil)
        #expect(suggest([[]]) == nil)
        #expect(suggest([[set(.nan, 10), set(-5, 10)]]) == nil)
        #expect(suggest([[set(60, 10)]], planned: 0) == nil)
        #expect(suggest([[set(60, 10)]], increment: 0) == nil)
        #expect(suggest([[set(60, 10)]], increment: .infinity) == nil)

        let badRange = ProgressionInput(
            repRange: RepRange(min: 10, max: 8),
            restRange: rest,
            loadIncrementKg: 2.5,
            plannedSetCount: 3,
            sessions: [ProgressionSession(date: day0, sets: [set(60, 10)])]
        )
        #expect(ProgressionEngine.suggest(badRange) == nil)
    }

    @Test("Hints show weights in pounds for lb users")
    func poundsHint() throws {
        let suggestion = try #require(suggest([[set(60, 12), set(60, 12), set(60, 12)]]))
        #expect(suggestion.hint(unit: .lb, locale: english).title == "Increase to 137.79 lb")
    }
}
