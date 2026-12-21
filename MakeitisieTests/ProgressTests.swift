import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// The Progress tab against an in-memory store seeded with the default
/// program: attendance marks, weigh-ins and exercise history.
@MainActor
@Suite("Progress")
struct ProgressTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let calendar = Calendar.current
    private let t0 = Date(timeIntervalSinceReferenceDate: 830_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "ProgressTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults, calendar: calendar)
        try services.seedIfNeeded()
        // Tracking started two months before "today", and every weekday is
        // planned, so any untrained past day without a mark is missed.
        let settings = try services.settings.current()
        settings.createdAt = try day(-60)
        settings.plannedWeekdays = Array(1...7)
        try services.settings.save()
    }

    private var progress: ProgressService { services.progress }

    /// `offset` days from `t0`'s day, at `hour`.
    private func day(_ offset: Int, hour: Int = 12) throws -> Date {
        let start = try #require(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: t0)))
        return try #require(calendar.date(byAdding: .hour, value: hour, to: start))
    }

    private func state(on date: Date) throws -> AttendanceDayState {
        try progress.attendanceCalendar().state(on: date, today: day(0))
    }

    private func upperA() throws -> ProgramDay {
        try #require(try services.programs.activeProgram()?.nextDay)
    }

    private func rows(_ sessionExercise: SessionExercise, by performer: Performer) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == performer }
    }

    /// Logs Upper A's bench press (its first exercise) at `weight` for each
    /// of my rows, 2:30 apart, and finishes unless told not to. Pass the
    /// same `upper` each time: finishing advances the program's next day.
    @discardableResult
    private func benchWorkout(
        on upper: ProgramDay,
        startingAt start: Date,
        weight: Double = 60,
        reps: Int = 8,
        duo: Bool = false,
        finish: Bool = true
    ) throws -> SessionExercise {
        let session = try services.workouts.start(day: upper, now: start)
        if duo {
            let partner = try services.partners.create(name: "Alex", keepsHistory: false)
            try services.workouts.enableDuo(with: partner, in: session)
        }
        let bench = try #require(session.orderedExercises.first)
        var time = start.addingTimeInterval(60)
        for row in rows(bench, by: .me) {
            try services.workouts.log(row, weightKg: weight, reps: reps, rir: nil, now: time)
            time.addTimeInterval(150)
        }
        for row in rows(bench, by: .partner) {
            try services.workouts.log(row, weightKg: 40, reps: 12, rir: nil, now: time)
            time.addTimeInterval(150)
        }
        if finish {
            try services.workouts.finish(session, now: time.addingTimeInterval(600))
        }
        return bench
    }

    // MARK: Attendance

    @Test("A past planned day is missed until it is marked; marks can be cleared")
    func restAndClear() throws {
        #expect(try state(on: day(-1)) == .missed)
        #expect(try progress.marking(on: day(-1)).marks == [.went(.lift), .went(.cardio), .went(.both), .rest])

        try progress.mark(.rest, on: day(-1), today: day(0))
        #expect(try state(on: day(-1)) == .rest)
        #expect(try progress.marking(on: day(-1)).marks == [.went(.lift), .went(.cardio), .went(.both), .clear])

        try progress.mark(.went(.cardio), on: day(-1), today: day(0))
        #expect(try state(on: day(-1)) == .went(.cardio))

        try progress.mark(.clear, on: day(-1), today: day(0))
        #expect(try state(on: day(-1)) == .missed)
        #expect(try progress.attendanceCalendar().streaks(today: day(0)) == AttendanceStreaks(current: 0, best: 0))
    }

    @Test("Days after today can't be marked")
    func futureDays() throws {
        #expect(throws: AttendanceError.futureDay) {
            try progress.mark(.went(.lift), on: try day(1), today: try day(0))
        }
        #expect(throws: AttendanceError.futureDay) {
            try progress.mark(.rest, on: try day(1, hour: 0), today: try day(0, hour: 23))
        }
        // Today is fine.
        try progress.mark(.went(.lift), on: day(0, hour: 23), today: day(0, hour: 8))
        #expect(try state(on: day(0)) == .went(.lift))
    }

    @Test("A logged workout's day stays a gym day and can only gain cardio")
    func loggedDay() throws {
        try progress.mark(.rest, on: day(-2), today: day(0))
        try benchWorkout(on: try upperA(), startingAt: day(-2, hour: 18))

        #expect(try state(on: day(-2)) == .went(.lift))
        let marking = try progress.marking(on: day(-2))
        #expect(marking.hasLoggedTraining)
        #expect(marking.marks == [.went(.cardio)])
        #expect(throws: AttendanceError.dayHasWorkout) {
            try progress.mark(.rest, on: try day(-2), today: try day(0))
        }
        #expect(throws: AttendanceError.dayHasWorkout) {
            try progress.mark(.clear, on: try day(-2), today: try day(0))
        }

        try progress.mark(.went(.cardio), on: day(-2), today: day(0))
        #expect(try state(on: day(-2)) == .went(.both))
        #expect(try progress.marking(on: day(-2)).marks.isEmpty)
        #expect(try progress.attendanceCalendar().streaks(today: day(0)).best == 1)
    }

    @Test("Planned weekdays come from Settings")
    func plannedWeekdays() throws {
        let settings = try services.settings.current()
        settings.plannedWeekdays = []
        try services.settings.save()
        #expect(try state(on: day(-1)) == .open)
        // Before tracking started nothing is missed.
        settings.plannedWeekdays = Array(1...7)
        try services.settings.save()
        #expect(try state(on: day(-61)) == .untracked)
    }

    // MARK: Body weight

    @Test("One weigh-in per day: logging again replaces it; invalid values and future days are refused")
    func weighIns() throws {
        let today = try day(0, hour: 9)
        let source = BodyWeightRepository(context: container.mainContext, calendar: calendar, now: { today })

        try source.log(kilograms: 82.4, on: day(-1, hour: 7))
        try source.log(kilograms: 82.0, on: day(-1, hour: 21))
        try source.log(kilograms: 81.6, on: day(0, hour: 7))
        #expect(try source.samples().map(\.kg) == [82.0, 81.6])

        #expect(throws: BodyWeightError.outOfRange(BodyWeightRules.validKilograms)) {
            try source.log(kilograms: 19.9, on: try day(0))
        }
        #expect(throws: BodyWeightError.outOfRange(BodyWeightRules.validKilograms)) {
            try source.log(kilograms: .nan, on: try day(0))
        }
        #expect(throws: BodyWeightError.futureDay) {
            try source.log(kilograms: 80, on: try day(1, hour: 0))
        }

        try source.delete(on: day(-1, hour: 0))
        #expect(try source.samples().map(\.kg) == [81.6])
        try source.delete(on: day(-5))
        #expect(try source.samples().count == 1)
    }

    // MARK: Exercise history

    @Test("Exercise history holds my finished sets only, newest workout first")
    func exerciseHistory() throws {
        let upper = try upperA()
        try benchWorkout(on: upper, startingAt: day(-5, hour: 17), weight: 60, duo: true)
        try benchWorkout(on: upper, startingAt: day(-3, hour: 17), weight: 62.5)
        let unfinished = try benchWorkout(on: upper, startingAt: day(-1, hour: 17), weight: 100, finish: false)

        let trained = try progress.trainedExercises()
        let bench = try #require(unfinished.exercise)
        let first = try #require(trained.first)
        #expect(first.exercise.persistentModelID == bench.persistentModelID)
        #expect(first.latest.sets.allSatisfy { $0.weightKg == 62.5 })
        let latestEstimate: Double = try #require(first.latestEstimateKg)
        let expectedEstimate: Double = 62.5 * (1.0 + 8.0 / 30.0)
        #expect(abs(latestEstimate - expectedEstimate) < 1e-9)

        let history = progress.progress(of: bench)
        #expect(history.sessions.count == 2)
        #expect(history.sessions.map { $0.sets.map(\.weightKg) } == [[62.5, 62.5, 62.5], [60, 60, 60]])
        #expect(history.sessions.first?.records == [.weight, .estimatedOneRepMax])
        // Sets are logged 150 s apart; rest leaves out the set itself (8 reps, estimated).
        let expectedRest: TimeInterval = 150 - RestMeasurement.estimatedSetDuration(reps: 8)
        #expect(history.averageRest == expectedRest)
    }
}
