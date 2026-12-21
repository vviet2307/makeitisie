import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Cardio sessions against an in-memory store: one session at a time,
/// finishing and logging with estimates, attendance, the nutrition link,
/// the HIIT guard and the cardio view models.
@MainActor
@Suite("Cardio service")
struct CardioServiceTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let calendar = Calendar.current
    /// A day in the past, so weigh-ins (checked against the real clock) are
    /// allowed.
    private let t0 = Date(timeIntervalSinceReferenceDate: 790_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "CardioServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults, calendar: calendar)
        try services.seedIfNeeded()
        // Tracking started a month before "today" and no weekday is planned,
        // so an untrained day reads as open, not missed.
        let settings = try services.settings.current()
        settings.createdAt = try day(-30)
        settings.plannedWeekdays = []
        try services.settings.save()
    }

    private var cardio: CardioService { services.cardio }
    private var nutrition: NutritionService { services.nutrition }

    /// `offset` days from `t0`'s day, at `hour`.
    private func day(_ offset: Int, hour: Int = 12) throws -> Date {
        let start = try #require(calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: t0)))
        return try #require(calendar.date(byAdding: .hour, value: hour, to: start))
    }

    private func state(on date: Date) throws -> AttendanceDayState {
        try services.progress.attendanceCalendar().state(on: date, today: day(0))
    }

    private func enterDeficit() throws {
        let inputs = TargetInputs(
            bodyWeightKg: 90,
            goalWeightKg: nil,
            heightCm: 180,
            age: 35,
            sex: .male,
            activityLevel: .moderatelyActive
        )
        let suggestion = try #require(TargetCalculator.suggest(inputs))
        try nutrition.saveSuggestedTargets(suggestion, inputs: inputs, now: day(-10))
    }

    // MARK: - Sessions

    @Test("One session at a time: never two cardio sessions, never next to a lift workout")
    func oneAtATime() throws {
        let liftDay = try #require(try services.programs.activeProgram()?.nextDay)
        let bike = try cardio.start(.bike, options: cardio.startOptions(for: .bike), now: day(0, hour: 7))
        #expect(bike.level == CardioRules.defaultLevel)
        #expect(bike.speedKmh == nil)

        #expect(throws: CardioServiceError.sessionInProgress) {
            try cardio.start(.run, options: cardio.startOptions(for: .run), now: day(0, hour: 8))
        }
        #expect(throws: WorkoutSessionError.cardioInProgress) {
            try services.workouts.start(day: liftDay, now: day(0, hour: 8))
        }

        try cardio.discard(bike)
        #expect(try cardio.activeSession() == nil)
        #expect(try cardio.records().isEmpty)

        let lift = try services.workouts.start(day: liftDay, now: day(0, hour: 9))
        #expect(throws: CardioServiceError.workoutInProgress) {
            try cardio.start(.bike, options: cardio.startOptions(for: .bike), now: day(0, hour: 10))
        }
        try services.workouts.discard(lift)
        #expect(throws: CardioError.invalidIntervalPlan) {
            try cardio.start(
                .intervals,
                options: CardioStartOptions(machine: .none, plan: IntervalPlan(workSeconds: 1, restSeconds: 0, rounds: 1)),
                now: day(0, hour: 11)
            )
        }
    }

    @Test("Finishing stores the details and the estimate, and marks a cardio day")
    func finishing() throws {
        let start = try day(-1, hour: 7)
        let walk = try cardio.start(
            .inclineWalk,
            options: CardioStartOptions(machine: CardioMachineSettings(speedKmh: 5, inclinePercent: 10, level: 3)),
            now: start
        )
        // Level doesn't apply to a treadmill walk.
        #expect(walk.level == nil)

        var details = cardio.finishDetails(for: walk, now: start.addingTimeInterval(45 * 60 + 20))
        #expect(details.durationSeconds == 2_720)
        #expect(details.speedKmh == 5)
        #expect(details.inclinePercent == 10)

        details.durationSeconds = 30
        #expect(throws: CardioError.durationOutOfRange) {
            try cardio.finish(walk, details: details)
        }

        details.durationSeconds = 45 * 60
        details.distanceKm = 3.5
        details.avgHeartRate = 128
        details.rpe = 5
        let expected = try cardio.energyContext().estimate(type: .inclineWalk, details: details)
        #expect(expected.method == .speedAndIncline)
        try cardio.finish(walk, details: details)

        #expect(walk.endedAt == start.addingTimeInterval(2_700))
        #expect(walk.distanceKm == 3.5)
        #expect(walk.avgHeartRate == 128)
        #expect(walk.estimatedKcal == Double(expected.kcal))
        #expect(try cardio.activeSession() == nil)
        #expect(try state(on: day(-1)) == .went(.cardio))
        #expect(throws: CardioServiceError.sessionFinished) {
            try cardio.finish(walk, details: details)
        }
    }

    @Test("A forgotten stop: the finish sheet starts at most 6 h and at least 1 min")
    func forgottenStop() throws {
        let bike = try cardio.start(.bike, options: cardio.startOptions(for: .bike), now: day(0, hour: 6))
        #expect(try cardio.finishDetails(for: bike, now: day(0, hour: 20)).durationSeconds == CardioRules.durationRange.upperBound)
        #expect(try cardio.finishDetails(for: bike, now: day(0, hour: 6)).durationSeconds == CardioRules.durationRange.lowerBound)
    }

    @Test("Past sessions: never in the future; settings that don't apply are dropped")
    func pastSessions() throws {
        #expect(throws: CardioServiceError.futureSession) {
            try cardio.logPast(.bike, startedAt: day(1), details: CardioDetails(durationSeconds: 1_800), now: day(0))
        }
        let walk = try cardio.logPast(
            .outdoorWalk,
            startedAt: day(-2, hour: 18),
            details: CardioDetails(durationSeconds: 1_800, level: 4),
            now: day(0)
        )
        #expect(walk.level == nil)
        #expect(walk.isFinished)
        #expect((walk.estimatedKcal ?? 0) > 0)
        #expect(try state(on: day(-2)) == .went(.cardio))
    }

    @Test("Deleting: a day stops counting as cardio only with its last session; a lift mark stays")
    func deleting() throws {
        let rower = try cardio.logPast(.rower, startedAt: day(-3, hour: 7), details: CardioDetails(durationSeconds: 900), now: day(0))
        let bike = try cardio.logPast(.bike, startedAt: day(-3, hour: 18), details: CardioDetails(durationSeconds: 900), now: day(0))
        try cardio.delete(rower)
        #expect(try state(on: day(-3)) == .went(.cardio))
        try cardio.delete(bike)
        #expect(try state(on: day(-3)) == .open)

        try services.progress.mark(.went(.lift), on: day(-5), today: day(0))
        let walk = try cardio.logPast(.outdoorWalk, startedAt: day(-5, hour: 18), details: CardioDetails(durationSeconds: 1_800), now: day(0))
        #expect(try state(on: day(-5)) == .went(.both))
        try cardio.delete(walk)
        #expect(try state(on: day(-5)) == .went(.lift))

        let running = try cardio.start(.run, options: cardio.startOptions(for: .run), now: day(0, hour: 7))
        #expect(throws: CardioServiceError.sessionInProgress) {
            try cardio.delete(running)
        }
    }

    @Test("Start options come from the last session of the type; a setting left out stays out")
    func startOptions() throws {
        #expect(try cardio.startOptions(for: .run) == CardioStartOptions(machine: CardioMachineSettings(speedKmh: 9, inclinePercent: 1)))
        #expect(try cardio.startOptions(for: .intervals).plan == .default)
        #expect(try cardio.startOptions(for: .outdoorWalk).machine == .none)

        try cardio.logPast(.run, startedAt: day(-2), details: CardioDetails(durationSeconds: 1_800, speedKmh: 10.5), now: day(0))
        #expect(try cardio.startOptions(for: .run).machine == CardioMachineSettings(speedKmh: 10.5))

        let plan = IntervalPlan(workSeconds: 40, restSeconds: 20, rounds: 10)
        let hiit = try cardio.start(.intervals, options: CardioStartOptions(machine: .none, plan: plan), now: day(0, hour: 7))
        #expect(hiit.plan == plan)
        try cardio.finish(hiit, details: CardioDetails(durationSeconds: 600))
        #expect(try cardio.startOptions(for: .intervals).plan == plan)
    }

    // MARK: - Nutrition and the HIIT guard

    @Test("Nutrition: cardio calories stay apart, and only the chosen share is added back")
    func nutritionLink() throws {
        try nutrition.saveManualTargets(MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60), now: day(-1))
        let run = try cardio.logPast(.run, startedAt: day(0, hour: 7), details: CardioDetails(durationSeconds: 1_800, speedKmh: 10), now: day(0))
        let kcal = try #require(run.estimatedKcal.map { Int($0.rounded()) })
        #expect(kcal > 0)

        var today = try nutrition.day(day(0))
        #expect(today.cardioKcal == kcal)
        #expect(today.budget?.kcalAllowance == 2_000)
        #expect(try nutrition.day(day(-1)).cardioKcal == 0)

        let settings = try services.settings.current()
        settings.cardioKcalAddBack = .half
        try services.settings.save()
        today = try nutrition.day(day(0))
        let added = CardioKcalAddBack.half.addedKcal(of: kcal)
        #expect(today.budget?.addedBackKcal == added)
        #expect(today.budget?.kcalAllowance == 2_000 + added)
        #expect(today.budget?.proteinToGo == 150)
    }

    @Test("In a deficit: calculator targets always; manual ones under maintenance with a known profile")
    func deficit() throws {
        #expect(try !nutrition.isInDeficit(on: day(0)))
        try enterDeficit()
        #expect(try nutrition.isInDeficit(on: day(0)))

        // The profile is filled by the calculator; manual targets also need a weigh-in.
        try nutrition.saveManualTargets(MacroTargets(kcal: 1_600, proteinG: 180, fatG: 60), now: day(-1))
        #expect(try !nutrition.isInDeficit(on: day(0)))
        try services.bodyWeight.log(kilograms: 90, on: day(-2))
        #expect(try nutrition.isInDeficit(on: day(0)))
        try nutrition.saveManualTargets(MacroTargets(kcal: 3_600, proteinG: 180, fatG: 80), now: day(0, hour: 6))
        #expect(try !nutrition.isInDeficit(on: day(0)))
    }

    @Test("HIIT guard: the 3rd interval session in 7 days in a deficit suggests Zone 2")
    func hiitGuard() throws {
        let now = try day(0, hour: 18)
        let short = CardioDetails(durationSeconds: 1_200)
        try cardio.logPast(.intervals, startedAt: day(-1, hour: 7), details: short, now: now)
        try cardio.logPast(.intervals, startedAt: day(-3, hour: 7), details: short, now: now)
        try cardio.logPast(.intervals, startedAt: day(-9, hour: 7), details: short, now: now)

        // Not in a deficit yet.
        #expect(try !cardio.suggestsZone2(beforeStarting: .intervals, now: now))

        try enterDeficit()
        #expect(try cardio.suggestsZone2(beforeStarting: .intervals, now: now))
        #expect(try !cardio.suggestsZone2(beforeStarting: .run, now: now))
        #expect(try !cardio.overview(now: now).suggestsZone2)

        try cardio.logPast(.intervals, startedAt: day(0, hour: 7), details: short, now: now)
        #expect(try cardio.overview(now: now).suggestsZone2)
    }

    // MARK: - View models

    @Test("Home: start again with the last settings, reopen a running session once after launch, delete")
    func homeViewModel() throws {
        let home = CardioHomeViewModel(services: services)
        try home.load(now: day(0))
        #expect(home.state == .ready)
        #expect(home.quickStart == nil)
        #expect(try home.startAgain(now: day(0, hour: 7)) == .failed)

        try cardio.logPast(
            .inclineWalk,
            startedAt: day(-1, hour: 7),
            details: CardioDetails(durationSeconds: 2_400, speedKmh: 5.5, inclinePercent: 12),
            now: day(0)
        )
        try home.load(now: day(0))
        let quickStart = try #require(home.quickStart)
        #expect(quickStart.type == .inclineWalk)
        #expect(home.detail(for: quickStart) == CardioFormat.machine(CardioMachineSettings(speedKmh: 5.5, inclinePercent: 12), unit: .km))
        #expect(home.recent.count == 1)

        #expect(try home.startAgain(now: day(0, hour: 7)) == .started)
        #expect(home.active?.type == .inclineWalk)
        #expect(try cardio.activeSession()?.inclinePercent == 12)
        // The first load found nothing running, so this screen never reopens it…
        #expect(!home.consumeRestoreRequest())
        // …but a fresh launch does, once.
        let relaunched = CardioHomeViewModel(services: services)
        try relaunched.load(now: day(0, hour: 8))
        #expect(relaunched.consumeRestoreRequest())
        #expect(!relaunched.consumeRestoreRequest())

        let row = try #require(home.recent.first)
        #expect(home.deletedCount == 0)
        home.delete(row)
        #expect(home.recent.isEmpty)
        // Drives the delete haptic.
        #expect(home.deletedCount == 1)
    }

    @Test("Home: with the HIIT notice due, Start again opens the start sheet instead")
    func startAgainNeedsReview() throws {
        try enterDeficit()
        let now = try day(0, hour: 18)
        try cardio.logPast(.intervals, startedAt: day(-1, hour: 7), details: CardioDetails(durationSeconds: 1_200), now: now)
        try cardio.logPast(.intervals, startedAt: day(-2, hour: 7), details: CardioDetails(durationSeconds: 1_200), now: now)
        let home = CardioHomeViewModel(services: services)
        home.load(now: now)
        #expect(home.startAgain(now: now) == .needsReview(.intervals))
        #expect(try cardio.activeSession() == nil)

        let sheet = CardioStartViewModel(type: .intervals, cardio: cardio, now: now)
        #expect(sheet.suggestsZone2)
        #expect(sheet.usesIntervals)
    }

    @Test("Start sheet: pre-filled, steppers stay in range, a second session is refused")
    func startViewModel() throws {
        let sheet = try CardioStartViewModel(type: .run, cardio: cardio, now: day(0, hour: 7))
        #expect(sheet.machine == CardioMachineSettings(speedKmh: 9, inclinePercent: 1))
        #expect(!sheet.usesIntervals)
        sheet.machine.speedKmh = CardioStepping.speed(9, by: 5, unit: .km)
        #expect(try sheet.start(now: day(0, hour: 7)))
        #expect(try cardio.activeSession()?.speedKmh == 9.5)

        let second = try CardioStartViewModel(type: .bike, cardio: cardio, now: day(0, hour: 8))
        #expect(try !second.start(now: day(0, hour: 8)))
        #expect(second.errorAlert.isPresented)
    }

    @Test("Steppers: mph steps on its own grid and never leaves the stored range")
    func stepping() {
        let mph = CardioStepping.speed(5, by: 1, unit: .mi)
        #expect(abs(DistanceUnit.mi.fromKilometers(mph) - 3.2) < 0.000_1)
        #expect(CardioStepping.speed(CardioRules.speedRangeKmh.lowerBound, by: -1, unit: .mi) == CardioRules.speedRangeKmh.lowerBound)
        #expect(CardioStepping.speed(CardioRules.speedRangeKmh.upperBound, by: 1, unit: .mi) <= CardioRules.speedRangeKmh.upperBound)
        #expect(CardioStepping.duration(2_720, byMinutes: -1) == 44 * 60)
        #expect(CardioStepping.duration(90, byMinutes: -10) == 60)
        #expect(CardioStepping.intervalSeconds(30, by: -10, in: IntervalPlan.workRange) == 5)
        #expect(CardioStepping.rpe(10, by: 1) == 10)
        #expect(CardioStepping.startingDistance(speedKmh: 6, durationSeconds: 1_800, unit: .km) == 3)
        #expect(CardioFormat.duration(3_900) == "1 h 05 min")
        #expect(CardioFormat.duration(2_700) == "45 min")
    }

    @Test("Finish sheet (past session): type switch re-fills settings, details build the estimate, the future is refused")
    func finishViewModel() throws {
        let sheet = try CardioFinishViewModel(mode: .past, cardio: cardio, settings: services.settings, now: day(0, hour: 12))
        #expect(sheet.isPast)
        #expect(sheet.type == .inclineWalk)
        #expect(sheet.details.durationSeconds == CardioFinishViewModel.defaultPastMinutes * 60)
        #expect(sheet.machine == .defaults(for: .inclineWalk))

        sheet.type = .stairClimber
        #expect(sheet.machine == CardioMachineSettings(level: CardioRules.defaultLevel))
        #expect(!sheet.showsDistance)

        sheet.type = .run
        sheet.addDistance()
        #expect(sheet.details.distanceKm == 4.5)
        sheet.stepDuration(byMinutes: 10)
        #expect(sheet.durationText == "40 min")
        sheet.addHeartRate()
        #expect(sheet.heartRateText == "\(CardioRules.defaultHeartRate)")
        sheet.addRPE()
        #expect(sheet.details.rpe == CardioStepping.defaultRPE)
        #expect(sheet.estimate?.method == .speedAndIncline)

        sheet.startedAt = try day(1)
        #expect(sheet.validationMessage != nil)
        sheet.startedAt = try day(0, hour: 9)
        #expect(sheet.validationMessage == nil)
        #expect(sheet.save())

        let saved = try #require(try cardio.records().last)
        #expect(saved.type == .run)
        #expect(saved.durationSeconds == 40 * 60)
        #expect(saved.distanceKm == 4.5)
        #expect(saved.avgHeartRate == CardioRules.defaultHeartRate)
    }

    @Test("Finish sheet (running session): saving ends it; discarding deletes it")
    func finishRunning() throws {
        let walk = try cardio.start(.outdoorWalk, options: cardio.startOptions(for: .outdoorWalk), now: day(0, hour: 7))
        let sheet = try CardioFinishViewModel(mode: .finish(walk), cardio: cardio, settings: services.settings, now: day(0, hour: 7))
        #expect(!sheet.isPast)
        // The type of a running session can't change.
        sheet.type = .run
        #expect(sheet.type == .outdoorWalk)
        #expect(sheet.discard())
        #expect(try cardio.activeSession() == nil)
        #expect(try cardio.records().isEmpty)
    }

    @Test("Live screen: interval phases with countdowns, the next change, and machine changes saved after a pause")
    func liveViewModel() throws {
        let start = try day(0, hour: 7)
        let plan = IntervalPlan(workSeconds: 30, restSeconds: 60, rounds: 2)
        let hiit = try cardio.start(.intervals, options: CardioStartOptions(machine: .none, plan: plan), now: start)
        let live = LiveCardioViewModel(services: services)
        live.load()
        #expect(live.type == .intervals)

        let early = live.display(at: start.addingTimeInterval(10))
        #expect(early.elapsed == "0:10")
        #expect(early.phase?.kind == .work)
        #expect(early.phase?.round == 1)
        #expect(early.phase?.remaining == "0:20")
        #expect(early.phase?.next == "Then rest 1:00")
        #expect(live.nextPhaseChange(after: start.addingTimeInterval(10)) == start.addingTimeInterval(30))

        let lastRest = live.display(at: start.addingTimeInterval(150))
        #expect(lastRest.phase?.kind == .rest)
        #expect(lastRest.phase?.next == "Last round")
        #expect(live.nextPhaseChange(after: start.addingTimeInterval(150)) == start.addingTimeInterval(180))

        let done = live.display(at: start.addingTimeInterval(200))
        #expect(done.phase == nil)
        #expect(done.isIntervalsDone)
        #expect(live.nextPhaseChange(after: start.addingTimeInterval(200)) == nil)
        try cardio.discard(hiit)

        try cardio.start(
            .inclineWalk,
            options: CardioStartOptions(machine: CardioMachineSettings(speedKmh: 5, inclinePercent: 10)),
            now: day(0, hour: 8)
        )
        let walk = LiveCardioViewModel(services: services)
        walk.load()
        walk.machine.inclinePercent = 12
        // Saved once the taps pause, or right away before finishing.
        #expect(try cardio.activeSession()?.inclinePercent == 10)
        #expect(walk.prepareToFinish() != nil)
        #expect(try cardio.activeSession()?.inclinePercent == 12)
        #expect(walk.discard())
        #expect(walk.isEnded)
    }

    @Test("Progress: 12 weeks oldest first, the goal and heart rates in the window")
    func progressViewModel() throws {
        try cardio.logPast(.run, startedAt: day(-1, hour: 7), details: CardioDetails(durationSeconds: 1_800, distanceKm: 5, avgHeartRate: 150), now: day(0))
        try cardio.logPast(.bike, startedAt: day(-200, hour: 7), details: CardioDetails(durationSeconds: 1_800, avgHeartRate: 120), now: day(0))
        let progress = CardioProgressViewModel(services: services, calendar: calendar)
        try progress.load(now: day(0))
        #expect(progress.weeks.count == CardioStats.chartWeeks)
        #expect(progress.hasSessions)
        #expect(progress.hasDistance)
        #expect(progress.totalSessions == 1)
        #expect(progress.heartRates.map(\.bpm) == [150])
        #expect(progress.targetMinutes == 150)
        #expect(try progress.week(containing: day(-1, hour: 9))?.sessions == 1)
        // What VoiceOver says about the charts.
        #expect(progress.minutesChartSummary == "1 session in 12 weeks, \(progress.averageMinutes) min a week on average. Goal 150 min, reached in 0 of 12 weeks.")
        #expect(progress.distanceChartSummary == "\(CardioFormat.distance(km: 5, unit: progress.distanceUnit)) in 12 weeks, from sessions with a distance.")
    }
}
