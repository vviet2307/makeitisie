import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Set prefill and one-rep max")
struct SetLoggingTests {
    private let range = RepRange(min: 8, max: 12)

    @Test("Without history rows start empty at the bottom of the range")
    func noHistory() {
        let rows = SetPrefill.rows(count: 3, repRange: range, lastPerformance: [])
        #expect(rows == Array(repeating: PrefilledSet(weightKg: 0, targetReps: 8), count: 3))
    }

    @Test("Repeats last performance set by set, reusing the final set when there were fewer")
    func repeatsLast() {
        let last = [PerformedSet(weightKg: 60, reps: 10), PerformedSet(weightKg: 62.5, reps: 9)]
        let rows = SetPrefill.rows(count: 3, repRange: range, lastPerformance: last)
        #expect(rows == [
            PrefilledSet(weightKg: 60, targetReps: 10),
            PrefilledSet(weightKg: 62.5, targetReps: 9),
            PrefilledSet(weightKg: 62.5, targetReps: 9),
        ])
    }

    @Test("Target reps stay inside the rep range")
    func clampsReps() {
        let last = [PerformedSet(weightKg: 40, reps: 15), PerformedSet(weightKg: 40, reps: 5)]
        let rows = SetPrefill.rows(count: 2, repRange: range, lastPerformance: last)
        #expect(rows.map(\.targetReps) == [12, 8])
    }

    @Test("Zero or negative counts produce no rows")
    func emptyCount() {
        #expect(SetPrefill.rows(count: 0, repRange: range, lastPerformance: []).isEmpty)
        #expect(SetPrefill.rows(count: -1, repRange: range, lastPerformance: []).isEmpty)
    }

    @Test("Epley estimate")
    func epley() throws {
        #expect(OneRepMax.epley(weightKg: 100, reps: 1) == 100)
        let estimate = try #require(OneRepMax.epley(weightKg: 100, reps: 10))
        #expect(abs(estimate - 133.333) < 0.001)
        #expect(OneRepMax.epley(weightKg: 0, reps: 10) == nil)
        #expect(OneRepMax.epley(weightKg: 100, reps: 0) == nil)
        #expect(OneRepMax.epley(weightKg: .infinity, reps: 5) == nil)
    }

    @Test("Default rep ranges by category")
    func defaultRepRanges() {
        #expect(TrainingDefaults.repRange(for: .heavyCompound) == RepRange(min: 6, max: 10))
        #expect(TrainingDefaults.repRange(for: .accessoryCompound) == RepRange(min: 8, max: 12))
        #expect(TrainingDefaults.repRange(for: .isolation) == RepRange(min: 10, max: 15))
        for category in ExerciseCategory.allCases {
            #expect(TrainingDefaults.repRange(for: category).isValid)
        }
    }
}
