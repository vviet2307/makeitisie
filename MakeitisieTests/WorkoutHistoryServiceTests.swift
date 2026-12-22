import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Correcting and deleting finished workouts against an in-memory store
/// seeded with the default program (Upper A starts with the bench press).
@MainActor
@Suite("Workout history")
struct WorkoutHistoryServiceTests {
    private let container: ModelContainer
    private let services: AppServices
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        let defaults = try #require(UserDefaults(suiteName: "WorkoutHistoryServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults)
        try services.seedIfNeeded()
    }

    private var history: WorkoutHistoryService { services.history }
    private var context: ModelContext { container.mainContext }

    private func upperA() throws -> ProgramDay {
        try #require(try services.programs.activeProgram()?.orderedDays.first)
    }

    /// A finished Upper A with `reps` logged on the bench press at `weightKg`.
    @discardableResult
    private func benchWorkout(at start: Date, weightKg: Double = 60, reps: [Int] = [10, 9, 8]) throws -> WorkoutRecord {
        let session = try services.workouts.start(day: try upperA(), now: start)
        let bench = try #require(session.orderedExercises.first)
        for (index, count) in reps.enumerated() {
            try services.workouts.log(
                bench.orderedSets[index],
                weightKg: weightKg,
                reps: count,
                rir: nil,
                now: start.addingTimeInterval(Double(index + 1) * 180)
            )
        }
        try services.workouts.finish(session, now: start.addingTimeInterval(1_800))
        return try history.workout(session.persistentModelID)
    }

    private func attendanceDays() throws -> Int {
        try context.fetchCount(FetchDescriptor<AttendanceDay>())
    }

    @Test("Finished workouts are listed newest first; a running one isn't")
    func listing() throws {
        let first = try benchWorkout(at: t0)
        let second = try benchWorkout(at: t0.addingTimeInterval(3 * 86_400))
        let running = try services.workouts.start(day: try upperA(), now: t0.addingTimeInterval(6 * 86_400))

        #expect(try history.workouts().map(\.id) == [second.id, first.id])
        #expect(try history.workouts(limit: 1).map(\.id) == [second.id])
        #expect(throws: WorkoutHistoryError.workoutMissing) { try history.workout(running.persistentModelID) }

        #expect(first.title == "Upper A")
        #expect(first.programName == DefaultProgram.name)
        #expect(first.duration == 1_800)
        #expect(first.setCount == 3)
        #expect(first.volumeKg == 60 * 27)
        #expect(first.exercises.map(\.name) == ["Barbell Bench Press"])
        #expect(first.exercises.first?.sets.map(\.number) == [1, 2, 3])
    }

    @Test("Correcting a mistyped weight corrects the pre-fill too")
    func correction() throws {
        let workout = try benchWorkout(at: t0, weightKg: 600)
        let sets = try #require(workout.exercises.first?.sets)
        for set in sets {
            try history.update(set.id, in: workout.id, weightKg: 60, reps: set.reps, rir: 1)
        }

        let corrected = try history.workout(workout.id)
        #expect(corrected.volumeKg == 60 * 27)
        #expect(corrected.exercises.first?.sets.map(\.rir) == [1, 1, 1])
        #expect(corrected.exercises.first?.sets.map(\.restBefore) == sets.map(\.restBefore))

        let next = try services.workouts.start(day: try upperA(), now: t0.addingTimeInterval(86_400))
        #expect(try #require(next.orderedExercises.first?.orderedSets.first).weightKg < 70)
    }

    @Test("Values the logging screen refuses are refused here, and nothing changes")
    func invalidCorrection() throws {
        let workout = try benchWorkout(at: t0)
        let set = try #require(workout.exercises.first?.sets.first)
        #expect(throws: (any Error).self) {
            try history.update(set.id, in: workout.id, weightKg: -5, reps: 8, rir: nil)
        }
        #expect(throws: (any Error).self) {
            try history.update(set.id, in: workout.id, weightKg: 60, reps: SetLoggingLimits.reps.upperBound + 1, rir: nil)
        }
        #expect(try history.workout(workout.id) == workout)
    }

    @Test("Deleting a set renumbers the rest; the last one can't go")
    func deleteSets() throws {
        let workout = try benchWorkout(at: t0)
        let sets = try #require(workout.exercises.first?.sets)

        try history.deleteSet(sets[0].id, in: workout.id)
        let remaining = try #require(try history.workout(workout.id).exercises.first?.sets)
        #expect(remaining.map(\.reps) == [9, 8])
        #expect(remaining.map(\.number) == [1, 2])

        #expect(throws: WorkoutHistoryError.setMissing) { try history.deleteSet(sets[0].id, in: workout.id) }
        try history.deleteSet(sets[1].id, in: workout.id)
        #expect(throws: WorkoutHistoryError.lastSet) { try history.deleteSet(sets[2].id, in: workout.id) }
        #expect(try history.workout(workout.id).setCount == 1)
    }

    @Test("Deleting the only set of an exercise removes the exercise")
    func deleteExercise() throws {
        let session = try services.workouts.start(day: try upperA(), now: t0)
        let exercises = session.orderedExercises
        for index in 0..<3 {
            try services.workouts.log(
                exercises[index].orderedSets[0],
                weightKg: 40,
                reps: 8,
                rir: nil,
                now: t0.addingTimeInterval(Double(index + 1) * 200)
            )
        }
        try services.workouts.finish(session, now: t0.addingTimeInterval(1_800))
        let workout = try history.workout(session.persistentModelID)
        #expect(workout.exercises.count == 3)

        try history.deleteSet(try #require(workout.exercises[0].sets.first).id, in: workout.id)
        #expect(try history.workout(workout.id).exercises.map(\.name) == workout.exercises.dropFirst().map(\.name))
        #expect(session.orderedExercises.map(\.order) == [0, 1])
    }

    @Test("Deleting a workout clears its lift day only when no other workout is left on it")
    func deleteWorkout() throws {
        let morning = try benchWorkout(at: t0)
        let later = try benchWorkout(at: t0.addingTimeInterval(3_600))
        #expect(try attendanceDays() == 1)

        try history.delete(morning.id)
        #expect(try history.workouts().map(\.id) == [later.id])
        #expect(try attendanceDays() == 1)

        try history.delete(later.id)
        #expect(try history.workouts().isEmpty)
        #expect(try attendanceDays() == 0)
        #expect(try context.fetchCount(FetchDescriptor<LoggedSet>()) == 0)
        #expect(throws: WorkoutHistoryError.workoutMissing) { try history.delete(later.id) }
    }

    @Test("Notes are trimmed and limited")
    func notes() throws {
        let workout = try benchWorkout(at: t0)
        try history.updateNotes("  Shoulder felt fine \n", of: workout.id)
        #expect(try history.workout(workout.id).notes == "Shoulder felt fine")

        let limit = WorkoutHistoryService.notesMaxLength
        #expect(throws: WorkoutHistoryError.notesTooLong(limit)) {
            try history.updateNotes(String(repeating: "a", count: limit + 1), of: workout.id)
        }
        #expect(try history.workout(workout.id).notes == "Shoulder felt fine")
    }

    @Test("The list groups by month, newest first")
    func months() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        // 9 May 2026, then the days around the end of the month.
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        try benchWorkout(at: start)
        try benchWorkout(at: start.addingTimeInterval(2 * 86_400))
        try benchWorkout(at: start.addingTimeInterval(40 * 86_400))

        let months = WorkoutHistoryViewModel.months(of: try history.workouts(), calendar: calendar)
        #expect(months.map(\.workouts.count) == [1, 2])
        #expect(months.map(\.id) == months.map(\.id).sorted(by: >))
        #expect(months.last?.workouts.first?.startedAt == start.addingTimeInterval(2 * 86_400))
    }

    @Test("The detail screen keeps typed notes while a set is corrected")
    func detailViewModel() throws {
        let workout = try benchWorkout(at: t0)
        let viewModel = WorkoutDetailViewModel(workoutID: workout.id, services: services)
        viewModel.load()
        viewModel.notes = "Felt strong"

        let entry = try #require(viewModel.workout?.exercises.first)
        var correction = SetCorrection(set: try #require(entry.sets.first), entry: entry)
        correction.weightKg = 62.5
        #expect(viewModel.save(correction))
        #expect(viewModel.workout?.exercises.first?.sets.first?.weightKg == 62.5)
        #expect(viewModel.notes == "Felt strong")

        viewModel.commitNotes()
        #expect(try history.workout(workout.id).notes == "Felt strong")

        viewModel.deleteWorkout()
        #expect(viewModel.isDeleted)
        viewModel.commitNotes()
        #expect(viewModel.errorAlert.message == nil)
    }

    // MARK: - Forgotten workouts

    @Test("A workout left running can end at its last set")
    func forgottenFinish() throws {
        let session = try services.workouts.start(day: try upperA(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        let lastSet = t0.addingTimeInterval(600)
        try services.workouts.log(bench.orderedSets[0], weightKg: 60, reps: 8, rir: nil, now: lastSet)

        #expect(services.workouts.forgottenEnd(of: session, now: lastSet.addingTimeInterval(20 * 60)) == nil)
        let end = try #require(services.workouts.forgottenEnd(of: session, now: lastSet.addingTimeInterval(5 * 3_600)))
        #expect(end == lastSet)
        #expect(try services.workouts.finish(session, now: end).duration == 600)
    }
}
