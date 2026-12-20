import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Personal records and strength trend")
struct PersonalRecordsTests {
    private let english = Locale(identifier: "en_US")
    private let now = Date(timeIntervalSinceReferenceDate: 6_000_000)

    private func set(_ weight: Double, _ reps: Int) -> PerformedSet {
        PerformedSet(weightKg: weight, reps: reps)
    }

    private func kinds(_ today: [PerformedSet], _ history: [PerformedSet]) -> [PersonalRecord.Kind] {
        PersonalRecords.detect(exerciseName: "Bench", sets: today, history: history).map(\.kind)
    }

    // MARK: Records

    @Test("The first workout of an exercise is the baseline")
    func firstWorkoutHasNoRecords() {
        #expect(kinds([set(100, 5)], []).isEmpty)
        #expect(kinds([], [set(60, 10)]).isEmpty)
    }

    @Test("A heavier weight is a weight record, and usually an e1RM record too")
    func weightRecord() throws {
        let records = PersonalRecords.detect(exerciseName: "Bench", sets: [set(60, 10), set(65, 5)], history: [set(60, 10), set(62.5, 6)])
        #expect(records.map(\.kind) == [.weight])
        #expect(records.first?.set == set(65, 5))

        let both = PersonalRecords.detect(exerciseName: "Bench", sets: [set(65, 8)], history: [set(62.5, 8)])
        #expect(both.map(\.kind) == [.weight, .estimatedOneRepMax])
        #expect(both.allSatisfy { $0.exerciseName == "Bench" })
    }

    @Test("More reps at a weight, or than anything heavier, is a rep record")
    func repRecord() throws {
        #expect(kinds([set(60, 11)], [set(60, 10), set(65, 6)]) == [.reps, .estimatedOneRepMax])
        // 62.5 × 7 beats the best at 62.5 kg or heavier (65 × 6), but not the e1RM of 60 × 10.
        let records = PersonalRecords.detect(exerciseName: "Bench", sets: [set(62.5, 7)], history: [set(60, 10), set(65, 6)])
        #expect(records.map(\.kind) == [.reps])
        // Equal reps are not a record.
        #expect(kinds([set(60, 10)], [set(60, 10)]).isEmpty)
    }

    @Test("Only the heaviest rep record of the workout is kept")
    func oneRepRecordPerExercise() throws {
        let records = PersonalRecords.detect(
            exerciseName: "Bench",
            sets: [set(50, 15), set(60, 11)],
            history: [set(60, 10), set(50, 12)]
        )
        let reps = try #require(records.first { $0.kind == .reps })
        #expect(reps.set == set(60, 11))
        #expect(records.filter { $0.kind == .reps }.count == 1)
    }

    @Test("Unloaded exercises can set rep records only")
    func unloadedRecords() {
        #expect(kinds([set(0, 15)], [set(0, 12)]) == [.reps])
        #expect(kinds([set(0, 12)], [set(0, 12)]).isEmpty)
    }

    @Test("Zero-rep and invalid sets never count")
    func invalidSetsIgnored() {
        #expect(kinds([set(200, 0)], [set(60, 10)]).isEmpty)
        #expect(kinds([set(.nan, 5), set(-10, 5)], [set(60, 10)]).isEmpty)
        // Zero-rep attempts are no baseline either.
        #expect(kinds([set(65, 5)], [set(500, 0)]).isEmpty)
    }

    @Test("Record lines read naturally in either unit")
    func details() {
        let weight = PersonalRecord(exerciseName: "Bench", kind: .weight, set: set(100, 3))
        #expect(weight.detail(unit: .kg, locale: english) == "Heaviest weight · 100 kg × 3")

        let reps = PersonalRecord(exerciseName: "Bench", kind: .reps, set: set(80, 9))
        #expect(reps.detail(unit: .kg, locale: english) == "Most reps at 80 kg · 9 reps")
        let bodyweight = PersonalRecord(exerciseName: "Pull-up", kind: .reps, set: set(0, 12))
        #expect(bodyweight.detail(unit: .kg, locale: english) == "Most reps · 12 reps")

        let estimate = PersonalRecord(exerciseName: "Bench", kind: .estimatedOneRepMax, set: set(90, 6))
        #expect(estimate.detail(unit: .kg, locale: english) == "Best e1RM · 108 kg (90 kg × 6)")
        #expect(estimate.detail(unit: .lb, locale: english) == "Best e1RM · 238.1 lb (198.42 lb × 6)")
    }

    // MARK: Summary

    @Test("The summary lists records and exercises to load heavier next time")
    func summaryRecordsAndIncreases() throws {
        let increase = ProgressionSuggestion(
            action: .increase,
            reason: .reachedTop(range: RepRange(min: 8, max: 12), incrementKg: 2.5),
            weightKg: 62.5,
            rows: []
        )
        let hold = ProgressionSuggestion(
            action: .hold,
            reason: .insideRange(reps: [10], range: RepRange(min: 8, max: 12)),
            weightKg: 80,
            rows: []
        )
        let summary = WorkoutSummary.make(
            exercises: [
                .init(name: "Bench", sets: [set(60, 12)], history: [set(60, 11)], next: increase),
                .init(name: "Squat", sets: [set(80, 10)], history: [set(85, 10)], next: hold),
                .init(name: "Push-up", sets: [set(0, 20)], history: [set(0, 15)], next: nil),
            ],
            startedAt: now,
            endedAt: now.addingTimeInterval(3_600)
        )
        #expect(summary.personalRecords.map(\.exerciseName) == ["Bench", "Bench", "Push-up"])
        #expect(summary.personalRecords.map(\.kind) == [.reps, .estimatedOneRepMax, .reps])
        #expect(summary.increases == [WorkoutSummary.Increase(exerciseName: "Bench", weightKg: 62.5)])
        #expect(summary.increases.first?.detail(unit: .kg, locale: english) == "62.5 kg")
        #expect(WorkoutSummary.Increase(exerciseName: "Dip", weightKg: 0).detail(unit: .kg) == "Add weight or a harder variation")
    }

    // MARK: Strength trend

    @Test("Declining means lower in each of the last three workouts, beyond noise")
    func declining() {
        #expect(StrengthTrend.isDeclining([90, 95, 100, 105]))
        #expect(StrengthTrend.isDeclining([90, 95, 100, 105, 50]))
        #expect(!StrengthTrend.isDeclining([90, 95, 100]))
        #expect(!StrengthTrend.isDeclining([96, 95, 100, 105]))
        // A 0.2% dip is noise.
        #expect(!StrengthTrend.isDeclining([99.8, 100, 105, 110]))
        #expect(!StrengthTrend.isDeclining([90, .nan, 100, 105]))
    }

    @Test("A deload week is suggested when most recent lifts decline")
    func deloadWeek() {
        let down = [90.0, 95, 100, 105]
        let up = [105.0, 100, 95, 90]
        func series(_ name: String, _ bests: [Double], daysAgo: Double = 1) -> StrengthTrend.Series {
            StrengthTrend.Series(exerciseName: name, bests: bests, latest: now.addingTimeInterval(-daysAgo * 86_400))
        }

        #expect(StrengthTrend.suggestsDeloadWeek([series("A", down), series("B", down), series("C", up)], now: now))
        #expect(!StrengthTrend.suggestsDeloadWeek([series("A", down), series("B", up), series("C", up)], now: now))
        // Half is not most.
        #expect(!StrengthTrend.suggestsDeloadWeek(
            [series("A", down), series("B", down), series("C", up), series("D", up)],
            now: now
        ))
        // Too few exercises with enough history.
        #expect(!StrengthTrend.suggestsDeloadWeek([series("A", down), series("B", down), series("C", [90, 95])], now: now))
        // Exercises not trained lately are left out.
        #expect(!StrengthTrend.suggestsDeloadWeek(
            [series("A", down), series("B", down, daysAgo: 40), series("C", up)],
            now: now
        ))
        #expect(StrengthTrend.deloadMessage.contains("calorie deficit"))
    }
}
