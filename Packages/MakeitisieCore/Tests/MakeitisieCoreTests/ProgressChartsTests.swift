import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Exercise progress and body weight")
struct ProgressChartsTests {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    /// Midnight UTC.
    private let day0 = Date(timeIntervalSinceReferenceDate: 789_955_200)

    private func day(_ offset: Int, hour: Double = 7) -> Date {
        day0.addingTimeInterval(Double(offset) * 86_400 + hour * 3_600)
    }

    private func set(_ weight: Double, _ reps: Int, rest: TimeInterval? = nil, _ status: RestStatus? = nil) -> ExerciseProgress.SetRecord {
        ExerciseProgress.SetRecord(weightKg: weight, reps: reps, restBefore: rest, restStatus: status)
    }

    // MARK: Exercise progress

    @Test("Points per workout, oldest first; history newest first with records")
    func exerciseProgress() throws {
        let progress = ExerciseProgress.make(exerciseName: "Bench", sessions: [
            ExerciseProgress.SessionRecord(date: day(7), sets: [set(62.5, 8), set(62.5, 8, rest: 200, .inRange)]),
            ExerciseProgress.SessionRecord(date: day(0), sets: [
                set(60, 10, rest: 400, .over), set(60, 9, rest: 150, .inRange), set(60, 8, rest: 100, .under),
            ]),
            ExerciseProgress.SessionRecord(date: day(3), sets: []),
        ])

        #expect(progress.sessions.map(\.date) == [day(7), day(0)])
        #expect(progress.sessions.map(\.records) == [[.weight], []])
        #expect(progress.topSetWeight.map(\.value) == [60, 62.5])
        #expect(progress.volume.map(\.value) == [1_620, 1_000])
        #expect(progress.totalReps.map(\.value) == [27, 16])
        let estimates = progress.estimatedOneRepMax.map(\.value)
        #expect(estimates.count == 2)
        #expect(abs(estimates[0] - 80) < 1e-9)
        #expect(abs(try #require(progress.bestEstimate).value - 80) < 1e-9)
        #expect(progress.sessions.first?.topSet == PerformedSet(weightKg: 62.5, reps: 8))
        #expect(!progress.isUnloaded)
    }

    @Test("Rest stats leave out the rest before each workout's first set")
    func restStats() throws {
        let progress = ExerciseProgress.make(exerciseName: "Bench", sessions: [
            ExerciseProgress.SessionRecord(date: day(0), sets: [
                set(60, 10, rest: 400, .over), set(60, 9, rest: 150, .inRange), set(60, 8, rest: 100, .under),
            ]),
            ExerciseProgress.SessionRecord(date: day(7), sets: [set(62.5, 8), set(62.5, 8, rest: 200, .inRange)]),
        ])
        #expect(progress.averageRest == 150)
        #expect(progress.restedInRange == WorkoutSummary.RestShare(inRange: 2, measured: 3))

        let unmeasured = ExerciseProgress.make(exerciseName: "Bench", sessions: [
            ExerciseProgress.SessionRecord(date: day(0), sets: [set(60, 10)]),
        ])
        #expect(unmeasured.averageRest == nil)
        #expect(unmeasured.restedInRange == nil)
    }

    @Test("Bodyweight history charts reps and has no load points")
    func unloaded() {
        let progress = ExerciseProgress.make(exerciseName: "Pull-up", sessions: [
            ExerciseProgress.SessionRecord(date: day(0), sets: [set(0, 8), set(0, 7)]),
            ExerciseProgress.SessionRecord(date: day(2), sets: [set(0, 10), set(.nan, 50)]),
        ])
        #expect(progress.isUnloaded)
        #expect(progress.topSetWeight.isEmpty)
        #expect(progress.bestEstimate == nil)
        #expect(progress.totalReps.map(\.value) == [15, 10])
        #expect(progress.sessions.first?.records == [.reps])
    }

    // MARK: Body weight

    @Test("One value per day (the latest), a trailing 7-day average and the change since the start")
    func bodyWeightDays() throws {
        let samples = (0..<14).map { BodyWeightSample(date: day($0), kg: 80 - 0.1 * Double($0)) }
            + [BodyWeightSample(date: day(0, hour: 6), kg: 85), BodyWeightSample(date: day(1, hour: 20), kg: 79.9)]
        let trend = BodyWeightTrend.make(samples: samples, calendar: utc)

        #expect(trend.days.count == 14)
        #expect(trend.days[0].kg == 80)
        #expect(trend.days[1].kg == 79.9)
        #expect(abs(trend.days[6].averageKg - 79.7) < 1e-9)
        // Day 13 averages days 7–13: 79.3 … 78.7.
        #expect(abs(try #require(trend.latest).averageKg - 79.0) < 1e-9)
        #expect(abs(try #require(trend.changeKg) + 1.0) < 1e-9)
        #expect(abs(try #require(trend.weeklyRateKg) + 0.7) < 1e-9)
        #expect(trend.days(since: day(10, hour: 0)).count == 4)
    }

    @Test("The weekly rate needs a week of data and only reads the last 28 days")
    func weeklyRate() throws {
        let short = (0..<6).map { BodyWeightSample(date: day($0), kg: 80 - 0.2 * Double($0)) }
        #expect(BodyWeightTrend.make(samples: short, calendar: utc).weeklyRateKg == nil)
        #expect(BodyWeightTrend.make(samples: [], calendar: utc).changeKg == nil)
        #expect(BodyWeightTrend.make(samples: [BodyWeightSample(date: day(0), kg: 80)], calendar: utc).changeKg == nil)

        let old = BodyWeightSample(date: day(0), kg: 120)
        let recent = (40..<55).map { BodyWeightSample(date: day($0), kg: 90 - 0.05 * Double($0 - 40)) }
        let trend = BodyWeightTrend.make(samples: [old] + recent, calendar: utc)
        #expect(abs(try #require(trend.weeklyRateKg) + 0.35) < 1e-9)
        // A gap longer than the window leaves the old day out of the average.
        #expect(trend.days[1].averageKg == 90)
    }

    @Test("Invalid weigh-ins are ignored")
    func invalidSamples() {
        let trend = BodyWeightTrend.make(samples: [
            BodyWeightSample(date: day(0), kg: 10),
            BodyWeightSample(date: day(1), kg: .nan),
            BodyWeightSample(date: day(2), kg: 500),
            BodyWeightSample(date: day(3), kg: 82.4),
        ], calendar: utc)
        #expect(trend.days.map(\.kg) == [82.4])
    }

    @Test("Day windows follow the calendar across a daylight-saving change")
    func daylightSaving() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        func march(_ day: Int) -> Date {
            newYork.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 7)) ?? .distantPast
        }
        // Clocks go forward on 8 March 2026.
        let samples = [BodyWeightSample(date: march(5), kg: 90)] + (6...12).map { BodyWeightSample(date: march($0), kg: 80) }
        let trend = BodyWeightTrend.make(samples: samples, calendar: newYork)
        #expect(trend.days.count == 8)
        let expectedAverage: Double = (90.0 + 80.0 * 6.0) / 7.0
        let difference: Double = abs(trend.days[6].averageKg - expectedAverage)
        #expect(difference < 1e-9)
        #expect(try #require(trend.latest).averageKg == 80)
    }

    @Test("Logging steps by 0.1 kg or 0.2 lb and stays in range")
    func stepping() {
        #expect(BodyWeightRules.step(80, by: 0.1, unit: .kg) == 80.1)
        #expect(BodyWeightRules.step(80, by: -1, unit: .kg) == 79)
        let pounds = BodyWeightRules.step(80, by: BodyWeightRules.fineStep(for: .lb), unit: .lb)
        #expect(WeightFormatter.value(fromKilograms: pounds, unit: .lb) == 176.6)
        #expect(BodyWeightRules.step(20, by: -1, unit: .kg) == 20)
        #expect(BodyWeightRules.step(400, by: 1, unit: .kg) == 400)
        #expect(BodyWeightRules.step(.nan, by: 0.1, unit: .kg) == 80.1)
        #expect(BodyWeightRules.isValid(80))
        #expect(!BodyWeightRules.isValid(19.9))
        #expect(BodyWeightRules.coarseStep(for: .lb) == 2)
    }
}
