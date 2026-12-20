import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Cardio")
struct CardioTests {
    /// Midnight UTC, a Tuesday.
    private let day0 = Date(timeIntervalSinceReferenceDate: 789_955_200)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 2
        return calendar
    }

    private func days(_ offset: Int, hours: Double = 18) -> Date {
        day0.addingTimeInterval(TimeInterval(offset) * 86_400 + hours * 3_600)
    }

    // MARK: Energy

    @Test("Walking and running with a known speed use the ACSM treadmill equations")
    func treadmill() {
        let walk = CardioEnergy.estimate(CardioEnergyInput(
            type: .inclineWalk, durationSeconds: 3_600, bodyWeightKg: 80, speedKmh: 5, inclinePercent: 10
        ))
        #expect(walk.method == .speedAndIncline)
        #expect(abs(walk.met - 7.667) < 0.001)
        #expect(walk.kcal == 613)
        #expect(walk.label == "≈ \(613.formatted()) kcal")

        let run = CardioEnergy.estimate(CardioEnergyInput(type: .run, durationSeconds: 1_800, bodyWeightKg: 70, speedKmh: 10))
        #expect(abs(run.met - 10.524) < 0.001)
        #expect(run.kcal == 368)
    }

    @Test("Other sessions use typical METs by effort: RPE first, then the heart-rate zone, then moderate")
    func typicalEffort() {
        let hard = CardioEnergy.estimate(CardioEnergyInput(type: .bike, durationSeconds: 2_700, bodyWeightKg: 80, rpe: 8))
        #expect(hard.method == .typicalEffort(.vigorous))
        #expect(hard.kcal == 528)

        let zone2 = CardioEnergy.estimate(CardioEnergyInput(
            type: .bike, durationSeconds: 3_600, bodyWeightKg: 80, avgHeartRate: 120, maxHeartRate: 190
        ))
        #expect(zone2.method == .typicalEffort(.light))
        #expect(zone2.kcal == 280)

        let unknown = CardioEnergy.estimate(CardioEnergyInput(type: .inclineWalk, durationSeconds: 3_600, bodyWeightKg: 80))
        #expect(unknown.method == .typicalEffort(.moderate))
        #expect(unknown.kcal == 440)

        #expect(CardioIntensity(rpe: 4) == .light)
        #expect(CardioIntensity(rpe: 6) == .moderate)
        #expect(CardioIntensity(rpe: 7) == .vigorous)
        #expect(CardioEnergy.intensity(rpe: nil, avgHeartRate: 80, maxHeartRate: 190) == .light)
        #expect(CardioEnergy.estimate(CardioEnergyInput(type: .run, durationSeconds: -5, bodyWeightKg: 80)).kcal == 0)
    }

    @Test("Heart-rate zones from an estimated maximum")
    func heartRateZones() {
        #expect(HeartRate.estimatedMax(age: 30) == 187)
        #expect(HeartRate.zone(for: 120, maxHeartRate: 187) == .two)
        #expect(HeartRate.zone(for: 112, maxHeartRate: 187) == .one)
        #expect(HeartRate.zone(for: 80, maxHeartRate: 187) == nil)
        #expect(HeartRate.zone(for: 195, maxHeartRate: 187) == .five)
        #expect(HeartRate.range(of: .two, maxHeartRate: 187) == 112...131)
        #expect(HeartRateZone.two.title == "Zone 2")
    }

    // MARK: Intervals

    @Test("The schedule derives every phase from the start and the plan")
    func schedule() {
        let start = days(0)
        let schedule = IntervalSchedule(plan: IntervalPlan(workSeconds: 30, restSeconds: 90, rounds: 3), startedAt: start)
        #expect(schedule.phases.count == 6)
        #expect(schedule.endsAt == start.addingTimeInterval(360))

        let rest = schedule.phase(at: start.addingTimeInterval(31))
        #expect(rest?.kind == .rest)
        #expect(rest?.round == 1)
        #expect(schedule.phase(at: start.addingTimeInterval(120))?.kind == .work)
        #expect(schedule.phase(at: start.addingTimeInterval(120))?.round == 2)
        #expect(schedule.phase(at: start.addingTimeInterval(360)) == nil)
        #expect(schedule.phase(at: start.addingTimeInterval(-1)) == nil)
        #expect(schedule.isFinished(at: start.addingTimeInterval(360)))

        let backToBack = IntervalSchedule(plan: IntervalPlan(workSeconds: 20, restSeconds: 0, rounds: 4), startedAt: start)
        #expect(backToBack.phases.count == 4)
        #expect(backToBack.endsAt == start.addingTimeInterval(80))

        #expect(IntervalPlan.default.summary == "30 s / 1:30 × 8")
        #expect(IntervalPlan.default.isValid)
        #expect(!IntervalPlan(workSeconds: 30, restSeconds: 90, rounds: 31).isValid)
    }

    @Test("Cues: one per change still ahead, then \"Intervals done\", nearest first and capped")
    func cues() throws {
        let start = days(0)
        let schedule = IntervalSchedule(plan: IntervalPlan(workSeconds: 30, restSeconds: 90, rounds: 3), startedAt: start)
        let cues = IntervalCue.cues(for: schedule, after: start.addingTimeInterval(31))
        #expect(cues.count == 5)
        let first = try #require(cues.first)
        #expect(first.title == "Work · round 2 of 3")
        #expect(first.body == "Go hard for 30 s.")
        #expect(first.fireDate == start.addingTimeInterval(120))
        #expect(cues[1].body == "Easy for 1:30.")
        #expect(cues.last?.title == "Intervals done")
        #expect(Set(cues.map(\.identifier)).count == cues.count)
        #expect(Set(cues.map(\.identifier)).isSubset(of: Set(IntervalCue.allIdentifiers())))

        #expect(IntervalCue.cues(for: schedule, after: start.addingTimeInterval(31), limit: 2).count == 2)
        #expect(IntervalCue.cues(for: schedule, after: start.addingTimeInterval(400)).isEmpty)
        #expect(IntervalCue.allIdentifiers().count == 61)
    }

    @Test("The Live Activity shows the phase until it ends, then the elapsed time only")
    func activityState() {
        let start = days(0)
        let schedule = IntervalSchedule(plan: IntervalPlan(workSeconds: 30, restSeconds: 90, rounds: 3), startedAt: start)
        let resting = CardioActivityState.make(type: .intervals, startedAt: start, schedule: schedule, now: start.addingTimeInterval(31))
        #expect(resting.phase?.title == "Rest · 1/3")
        #expect(resting.staleDate == start.addingTimeInterval(120))
        #expect(resting.symbol == CardioType.intervals.symbol)

        let done = CardioActivityState.make(type: .intervals, startedAt: start, schedule: schedule, now: start.addingTimeInterval(400))
        #expect(done.phase == nil)
        #expect(done.staleDate == nil)

        let steady = CardioActivityState.make(type: .bike, startedAt: start, schedule: nil, now: start)
        #expect(steady.typeName == "Bike")
        #expect(steady.phase == nil)
    }

    // MARK: Details

    @Test("Details need a 1 min–6 h duration; optional fields must be in range")
    func details() {
        #expect(CardioDetails(durationSeconds: 1_800, distanceKm: 3, avgHeartRate: 140, rpe: 6).validationError == nil)
        #expect(CardioDetails(durationSeconds: 30).validationError == .durationOutOfRange)
        #expect(CardioDetails(durationSeconds: 7 * 3_600).validationError == .durationOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, avgHeartRate: 250).validationError == .heartRateOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, rpe: 11).validationError == .rpeOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, speedKmh: .nan).validationError == .speedOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, inclinePercent: 45).validationError == .inclineOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, level: 0).validationError == .levelOutOfRange)
        #expect(CardioDetails(durationSeconds: 600, distanceKm: -1).validationError == .distanceOutOfRange)
    }

    @Test("Steppers move on their grid and stay in range")
    func stepping() {
        #expect(CardioRules.step(5.0, by: 0.1, step: 0.1, in: CardioRules.speedRangeKmh) == 5.1)
        #expect(CardioRules.step(29.95, by: 0.1, step: 0.1, in: CardioRules.speedRangeKmh) == 30)
        #expect(CardioRules.step(0.5, by: -0.1, step: 0.1, in: CardioRules.speedRangeKmh) == 0.5)
        #expect(CardioRules.step(10, by: 0.5, step: 0.5, in: CardioRules.inclineRange) == 10.5)
    }

    @Test("Types know their machine settings, symbols and whether distance applies")
    func types() {
        #expect(CardioType.run.settings == [.speed, .incline])
        #expect(CardioType.rower.settings == [.level])
        #expect(CardioType.intervals.settings.isEmpty)
        #expect(CardioType.outdoorWalk.tracksDistance)
        #expect(!CardioType.stairClimber.tracksDistance)
        #expect(Set(CardioType.allCases.map(\.symbol)).count == CardioType.allCases.count)
    }

    @Test("Distance follows the weight unit")
    func distanceUnit() {
        #expect(DistanceUnit(weightUnit: .kg) == .km)
        #expect(DistanceUnit(weightUnit: .lb) == .mi)
        #expect(DistanceUnit.mi.speedSymbol == "mph")
        #expect(DistanceUnit.mi.toKilometers(1) == 1.609344)
        #expect(abs(DistanceUnit.mi.fromKilometers(1.609344) - 1) < 1e-9)
    }

    // MARK: Stats

    @Test("Weekly minutes and distance, empty weeks included, oldest first")
    func weeks() throws {
        let records = [
            CardioRecord(type: .run, startedAt: days(0), durationSeconds: 1_800, distanceKm: 3),
            CardioRecord(type: .bike, startedAt: days(-1), durationSeconds: 1_200),
            CardioRecord(type: .run, startedAt: days(-2), durationSeconds: 2_700, distanceKm: 5),
            CardioRecord(type: .rower, startedAt: days(-15), durationSeconds: 600),
        ]
        let weeks = CardioStats.weeks(records, endingAt: days(0), count: 4, calendar: calendar)
        #expect(weeks.map(\.minutes) == [0, 10, 45, 50])
        #expect(weeks.map(\.sessions) == [0, 1, 1, 2])
        #expect(weeks.last?.distanceKm == 3)
        #expect(weeks.last?.start == day0.addingTimeInterval(-86_400))
        #expect(CardioStats.weeks(records, endingAt: days(0), count: 0, calendar: calendar).isEmpty)
        #expect(CardioStats.averageMinutes(weeks) == 26)
        #expect(CardioStats.averageMinutes([]) == 0)
    }

    @Test("A day's cardio calories add up the session estimates")
    func dailyKcal() {
        let records = [
            CardioRecord(type: .bike, startedAt: days(0, hours: 7), durationSeconds: 1_800, estimatedKcal: 200),
            CardioRecord(type: .run, startedAt: days(0, hours: 19), durationSeconds: 1_200, estimatedKcal: 150.4),
            CardioRecord(type: .run, startedAt: days(1, hours: 7), durationSeconds: 1_200, estimatedKcal: 300),
            CardioRecord(type: .other, startedAt: days(0, hours: 9), durationSeconds: 600),
        ]
        #expect(CardioStats.kcal(on: days(0), from: records, calendar: calendar) == 350)
    }

    @Test("HIIT guard: from the 3rd interval session in 7 days, only in a deficit")
    func hiitGuard() {
        let now = days(0)
        let records = [
            CardioRecord(type: .intervals, startedAt: days(-1), durationSeconds: 900),
            CardioRecord(type: .intervals, startedAt: days(-3), durationSeconds: 900),
            CardioRecord(type: .intervals, startedAt: days(-8), durationSeconds: 900),
            CardioRecord(type: .run, startedAt: days(-2), durationSeconds: 900),
        ]
        let count = HIITGuard.count(in: records, endingAt: now)
        #expect(count == 2)
        #expect(HIITGuard.suggestsZone2(sessions: count + 1, isInDeficit: true))
        #expect(!HIITGuard.suggestsZone2(sessions: count + 1, isInDeficit: false))
        #expect(!HIITGuard.suggestsZone2(sessions: count, isInDeficit: true))
    }

    // MARK: Nutrition link

    @Test("Cardio calories only raise the target by the chosen share")
    func addBack() {
        let targets = MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60)
        let eaten = Macros(kcal: 1_500, proteinG: 100, fatG: 40)
        #expect(MacroBudget(targets: targets, eaten: eaten, cardioKcal: 400).kcalLeft == 500)
        let half = MacroBudget(targets: targets, eaten: eaten, cardioKcal: 400, addBack: .half)
        #expect(half.addedBackKcal == 200)
        #expect(half.kcalAllowance == 2_200)
        #expect(half.kcalLeft == 700)
        #expect(half.proteinToGo == 50)
        #expect(MacroBudget(targets: targets, eaten: eaten, cardioKcal: 400, addBack: .full).kcalLeft == 900)
        #expect(MacroBudget(targets: targets, eaten: eaten, cardioKcal: -50, addBack: .full).kcalLeft == 500)
        #expect(CardioKcalAddBack.half.addedKcal(of: 315) == 158)
        #expect(CardioKcalAddBack.off.addedKcal(of: 315) == 0)
        #expect(TargetCalculator.maintenanceKcal(weightKg: 80, heightCm: 180, age: 30, sex: .male, activityLevel: .moderatelyActive) == 2_760)
    }
}
