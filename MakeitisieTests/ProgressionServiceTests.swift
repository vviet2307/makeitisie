import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Progression in the app: pre-filled rows, card hints, summary records and
/// flags, and the deload banner. Runs against an in-memory store seeded with
/// the default program (Upper A starts with Barbell Bench Press, 3 × 6–10,
/// rest 2:00–4:00, then Barbell Row and Overhead Press).
@MainActor
@Suite("Progression")
struct ProgressionServiceTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let t0 = Date(timeIntervalSinceReferenceDate: 820_000_000)
    private let english = Locale(identifier: "en_US")
    private let day: TimeInterval = 86_400

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "ProgressionServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults)
        try services.seedIfNeeded()
    }

    private var workouts: WorkoutSessionService { services.workouts }

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    private func upperA() throws -> ProgramDay {
        try #require(try services.programs.activeProgram()?.nextDay)
    }

    private func myRows(_ sessionExercise: SessionExercise) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == .me }
    }

    /// Logs the first exercise's sets with the given reps at `weight`, each
    /// `rest` seconds apart, starting `start` seconds after `t0`.
    @discardableResult
    private func benchWorkout(
        on programDay: ProgramDay,
        startingAt start: TimeInterval,
        weight: Double = 60,
        reps: [Int],
        rests: [TimeInterval]? = nil,
        finish: Bool = true
    ) throws -> (session: WorkoutSession, bench: SessionExercise, summary: WorkoutSummary?) {
        let session = try workouts.start(day: programDay, now: at(start))
        let bench = try #require(session.orderedExercises.first)
        var time = start + 60
        for (index, (row, count)) in zip(myRows(bench), reps).enumerated() {
            if index > 0 {
                time += rests?[safe: index - 1] ?? 200
            }
            try workouts.log(row, weightKg: weight, reps: count, rir: nil, now: at(time))
        }
        let summary = finish ? try workouts.finish(session, now: at(time + 600)) : nil
        return (session, bench, summary)
    }

    // MARK: Pre-fill and hints

    @Test("Every set at the top: the next workout pre-fills the increase and the card says so")
    func increase() throws {
        let programDay = try upperA()
        let first = try benchWorkout(on: programDay, startingAt: 0, reps: [10, 10, 10])
        let increment = first.bench.loadIncrementKg
        #expect(first.summary?.increases == [WorkoutSummary.Increase(exerciseName: "Barbell Bench Press", weightKg: 60 + increment)])

        let next = try workouts.start(day: programDay, now: at(day))
        let bench = try #require(next.orderedExercises.first)
        #expect(myRows(bench).map(\.weightKg) == Array(repeating: 60 + increment, count: 3))
        #expect(myRows(bench).map(\.targetReps) == [6, 6, 6])

        let viewModel = ActiveWorkoutViewModel(services: services)
        viewModel.load()
        let hint = try #require(viewModel.progressionHint(for: bench))
        #expect(hint.action == .increase)
        #expect(hint.title == "Increase to \(WeightFormatter.string(fromKilograms: 60 + increment, unit: .kg))")
    }

    @Test("Two workouts in a row under the minimum drop about 10%")
    func drop() throws {
        let programDay = try upperA()
        try benchWorkout(on: programDay, startingAt: 0, reps: [5, 5, 5])

        let afterOne = try workouts.start(day: programDay, now: at(day))
        let benchAfterOne = try #require(afterOne.orderedExercises.first)
        #expect(myRows(benchAfterOne).map(\.weightKg) == [60, 60, 60])
        #expect(myRows(benchAfterOne).map(\.targetReps) == [6, 6, 6])
        try workouts.discard(afterOne)

        try benchWorkout(on: programDay, startingAt: 2 * day, reps: [5, 4, 4])
        let next = try workouts.start(day: programDay, now: at(3 * day))
        let bench = try #require(next.orderedExercises.first)
        let dropped = ProgressionEngine.deloadWeight(from: 60, incrementKg: bench.loadIncrementKg)
        #expect(dropped < 60)
        #expect(myRows(bench).map(\.weightKg) == [dropped, dropped, dropped])
        #expect(myRows(bench).map(\.targetReps) == [6, 6, 6])
    }

    @Test("Misses after short rests mean rest longer, never a drop")
    func shortRestMissesDontDrop() throws {
        let programDay = try upperA()
        try benchWorkout(on: programDay, startingAt: 0, reps: [5, 5, 5])
        // The first set is fine; the next two follow 40 s rests and miss.
        try benchWorkout(on: programDay, startingAt: 2 * day, reps: [7, 4, 4], rests: [40, 40])

        let next = try workouts.start(day: programDay, now: at(4 * day))
        let bench = try #require(next.orderedExercises.first)
        #expect(myRows(bench).map(\.weightKg) == [60, 60, 60])

        let viewModel = ActiveWorkoutViewModel(services: services)
        viewModel.load()
        let hint = try #require(viewModel.progressionHint(for: bench))
        #expect(hint.action == .restLonger)
        #expect(hint.title == "Rest longer next set")
    }

    @Test("The card switches to \"Rest longer next set\" right after a short-rest miss")
    func liveHint() throws {
        let session = try workouts.start(day: try upperA(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        let rows = myRows(bench)
        let viewModel = ActiveWorkoutViewModel(services: services)
        viewModel.load()
        // No history: no hint yet.
        #expect(viewModel.progressionHint(for: bench) == nil)

        try workouts.log(rows[0], weightKg: 60, reps: 8, rir: nil, now: at(60))
        try workouts.log(rows[1], weightKg: 60, reps: 4, rir: nil, now: at(100))
        #expect(rows[1].restStatus == .under)
        #expect(viewModel.progressionHint(for: bench) == .restLongerNow)

        try workouts.log(rows[2], weightKg: 60, reps: 7, rir: nil, now: at(400))
        #expect(viewModel.progressionHint(for: bench) == nil)
    }

    // MARK: Summary

    @Test("The summary lists records beaten against earlier workouts only")
    func personalRecords() throws {
        let programDay = try upperA()
        let first = try benchWorkout(on: programDay, startingAt: 0, reps: [8, 8, 8])
        #expect(first.summary?.personalRecords.isEmpty == true)

        let session = try workouts.start(day: programDay, now: at(day))
        let rows = myRows(try #require(session.orderedExercises.first))
        try workouts.log(rows[0], weightKg: 62.5, reps: 8, rir: nil, now: at(day + 60))
        try workouts.log(rows[1], weightKg: 60, reps: 9, rir: nil, now: at(day + 260))
        let summary = try workouts.finish(session, now: at(day + 900))

        #expect(summary.personalRecords.map(\.kind) == [.weight, .reps, .estimatedOneRepMax])
        #expect(summary.personalRecords.allSatisfy { $0.exerciseName == "Barbell Bench Press" })
        #expect(summary.personalRecords.first?.detail(unit: .kg, locale: english) == "Heaviest weight · 62.5 kg × 8")
        // Not every set reached the top: nothing to load heavier.
        #expect(summary.increases.isEmpty)
    }

    // MARK: Deload week

    @Test("A broad strength dip shows the deload banner until dismissed, then again after a new workout")
    func deloadWeek() throws {
        let programDay = try upperA()
        let progression = services.progression
        var lastFinish = t0

        func workout(_ index: Int) throws {
            let start = Double(index) * 2 * day
            let session = try workouts.start(day: programDay, now: at(start))
            for (offset, sessionExercise) in session.orderedExercises.prefix(3).enumerated() {
                let row = try #require(myRows(sessionExercise).first)
                try workouts.log(row, weightKg: 100 - Double(index) * 5, reps: 5, rir: nil, now: at(start + 60 + Double(offset) * 200))
            }
            lastFinish = at(start + 3_600)
            try workouts.finish(session, now: lastFinish)
        }

        for index in 0..<3 {
            try workout(index)
        }
        #expect(!progression.isDeloadWeekDue(now: lastFinish.addingTimeInterval(day)))

        try workout(3)
        #expect(progression.isDeloadWeekDue(now: lastFinish.addingTimeInterval(day)))

        try progression.dismissDeloadWeek()
        #expect(!progression.isDeloadWeekDue(now: lastFinish.addingTimeInterval(day)))

        try workout(4)
        #expect(progression.isDeloadWeekDue(now: lastFinish.addingTimeInterval(day)))
        // Weeks later the dip is old news.
        #expect(!progression.isDeloadWeekDue(now: lastFinish.addingTimeInterval(40 * day)))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
