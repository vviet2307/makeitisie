import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Workout summary")
struct WorkoutSummaryTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test("Totals across exercises, skipping exercises without sets")
    func totals() throws {
        let summary = WorkoutSummary.make(
            exercises: [
                .init(name: "Bench", sets: [
                    PerformedSet(weightKg: 60, reps: 10),
                    PerformedSet(weightKg: 60, reps: 8),
                ]),
                .init(name: "Skipped", sets: []),
                .init(name: "Pull-up", sets: [PerformedSet(weightKg: 0, reps: 12)]),
            ],
            startedAt: start,
            endedAt: start.addingTimeInterval(3_600)
        )
        #expect(summary.duration == 3_600)
        #expect(summary.completedSets == 3)
        #expect(summary.totalReps == 30)
        #expect(summary.volumeKg == 1_080)
        #expect(summary.exercises.map(\.name) == ["Bench", "Pull-up"])
        let bench = try #require(summary.exercises.first)
        #expect(bench.volumeKg == 1_080)
        #expect(bench.bestSet == PerformedSet(weightKg: 60, reps: 10))
    }

    @Test("Best set: highest estimated 1RM, ties go to the heavier weight")
    func bestSet() {
        // 100 × 1 = 100; 90 × 4 = 102; 80 × 8 ≈ 101.3.
        let sets = [
            PerformedSet(weightKg: 100, reps: 1),
            PerformedSet(weightKg: 90, reps: 4),
            PerformedSet(weightKg: 80, reps: 8),
        ]
        #expect(WorkoutSummary.bestSet(in: sets) == PerformedSet(weightKg: 90, reps: 4))
        // 60 × 15 = 90 and 90 × 1 = 90: heavier wins.
        let tie = [PerformedSet(weightKg: 60, reps: 15), PerformedSet(weightKg: 90, reps: 1)]
        #expect(WorkoutSummary.bestSet(in: tie) == PerformedSet(weightKg: 90, reps: 1))
    }

    @Test("Unloaded sets rank by reps only when nothing was loaded")
    func unloaded() {
        let bodyweight = [PerformedSet(weightKg: 0, reps: 8), PerformedSet(weightKg: 0, reps: 12)]
        #expect(WorkoutSummary.bestSet(in: bodyweight) == PerformedSet(weightKg: 0, reps: 12))
        let mixed = [PerformedSet(weightKg: 0, reps: 20), PerformedSet(weightKg: 10, reps: 5)]
        #expect(WorkoutSummary.bestSet(in: mixed) == PerformedSet(weightKg: 10, reps: 5))
        #expect(WorkoutSummary.bestSet(in: []) == nil)
    }

    @Test("Negative durations are clamped")
    func clampedDuration() {
        let summary = WorkoutSummary.make(exercises: [], startedAt: start, endedAt: start.addingTimeInterval(-10))
        #expect(summary.duration == 0)
        #expect(summary.exercises.isEmpty)
    }
}
