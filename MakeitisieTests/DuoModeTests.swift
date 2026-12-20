import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Duo mode and adaptive rest against an in-memory store seeded with the
/// default program (Upper A starts with Barbell Bench Press, 3 × 6–10,
/// rest 2:00–4:00 with a 3:00 target).
@MainActor
@Suite("Duo mode and adaptive rest")
struct DuoModeTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let t0 = Date(timeIntervalSinceReferenceDate: 810_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "DuoModeTests.\(UUID().uuidString)"))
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

    private func rows(_ sessionExercise: SessionExercise, by performer: Performer) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == performer }
    }

    /// A Duo workout with Alex; returns the session and its bench press.
    private func duoWorkout(keepsHistory: Bool = false, day: ProgramDay? = nil, startingAt start: TimeInterval = 0) throws
        -> (session: WorkoutSession, bench: SessionExercise, partner: Partner) {
        let session = try workouts.start(day: try day ?? upperA(), now: at(start))
        let partner = try services.partners.all().first(where: { $0.name == "Alex" })
            ?? services.partners.create(name: "Alex", keepsHistory: keepsHistory)
        try workouts.enableDuo(with: partner, in: session)
        return (session, try #require(session.orderedExercises.first), partner)
    }

    // MARK: Duo rows and turns

    @Test("Turning Duo on adds a partner row next to each of the user's rows")
    func enablingDuo() throws {
        let (session, _, _) = try duoWorkout()

        #expect(session.isDuo)
        #expect(session.partner?.name == "Alex")
        for sessionExercise in session.orderedExercises {
            let mine = rows(sessionExercise, by: .me)
            let theirs = rows(sessionExercise, by: .partner)
            #expect(theirs.map(\.setIndex) == mine.map(\.setIndex))
            #expect(theirs.map(\.targetReps) == mine.map(\.targetReps))
            #expect(theirs.allSatisfy { !$0.isCompleted && $0.partner == nil })
        }
        #expect(workouts.timer.partner == PartnerClock(name: "Alex"))
        #expect(workouts.timer.state.turn == .me)

        // Choosing the same partner again adds nothing.
        let count = session.sets.count
        try workouts.enableDuo(with: try #require(session.partner), in: session)
        #expect(session.sets.count == count)
    }

    @Test("My log starts my rest and the partner's set; their log hands the turn back")
    func turns() throws {
        let (_, bench, _) = try duoWorkout()
        let mine = rows(bench, by: .me)
        let theirs = rows(bench, by: .partner)

        try workouts.log(mine[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        #expect(workouts.timer.phase.restTimer?.startedAt == at(60))
        #expect(workouts.timer.partner?.setStartedAt == at(60))
        #expect(workouts.timer.state.turn == .partner)

        try workouts.log(theirs[0], weightKg: 40, reps: 12, rir: nil, now: at(100))
        #expect(theirs[0].completedAt == at(100))
        #expect(theirs[0].setDuration == 40)
        #expect(theirs[0].restBefore == nil)
        #expect(workouts.timer.state.turn == .me)
        #expect(workouts.timer.phase.restTimer?.startedAt == at(60))

        // My rest is measured from my own last set, not the partner's:
        // 250 − 40 s estimated set − 60.
        try workouts.log(mine[1], weightKg: 60, reps: 10, rir: nil, now: at(250))
        #expect(mine[1].restBefore == 150)
        #expect(mine[1].restStatus == .inRange)
        // The partner's weight change only carries over to their own rows.
        #expect(theirs[1].weightKg == 40)
        #expect(mine[2].weightKg == 60)
    }

    @Test("The swap button hands the turn over; starting my set takes it back")
    func swapping() throws {
        _ = try duoWorkout()
        workouts.swapTurn(now: at(10))
        #expect(workouts.timer.partner?.setStartedAt == at(10))
        workouts.swapTurn(now: at(20))
        #expect(workouts.timer.state.turn == .me)

        workouts.swapTurn(now: at(30))
        workouts.startSet(now: at(40))
        #expect(workouts.timer.state.turn == .me)
        #expect(workouts.timer.phase.setStartedAt == at(40))
    }

    @Test("Undoing my set stops the partner's set it started")
    func undoStopsPartnerSet() throws {
        let (_, bench, _) = try duoWorkout()
        let row = try #require(rows(bench, by: .me).first)
        try workouts.log(row, weightKg: 60, reps: 10, rir: nil, now: at(60))
        try workouts.unlog(row)
        #expect(workouts.timer.phase == .idle)
        #expect(workouts.timer.state.turn == .me)
        #expect(workouts.timer.partner?.name == "Alex")
    }

    @Test("Adding and removing sets keeps both people's rows paired")
    func pairedRows() throws {
        let (_, bench, _) = try duoWorkout()
        let added = try workouts.addSet(to: bench)
        #expect(added.performedBy == .me)
        #expect(rows(bench, by: .partner).map(\.setIndex) == [0, 1, 2, 3])

        try workouts.removeSet(rows(bench, by: .me)[1])
        #expect(rows(bench, by: .me).map(\.setIndex) == [0, 1, 2])
        #expect(rows(bench, by: .partner).map(\.setIndex) == [0, 1, 2])
    }

    @Test("Turning Duo off deletes the partner's planned rows and keeps logged ones")
    func disablingDuo() throws {
        let (session, bench, _) = try duoWorkout()
        try workouts.log(rows(bench, by: .me)[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        try workouts.log(rows(bench, by: .partner)[0], weightKg: 40, reps: 12, rir: nil, now: at(100))

        try workouts.disableDuo(in: session)
        #expect(!session.isDuo)
        #expect(session.partner?.name == "Alex")
        #expect(session.sets.filter { $0.performedBy == .partner }.count == 1)
        #expect(workouts.timer.partner == nil)

        let (fresh, _, _) = try duoWorkout(startingAt: 0, discarding: session)
        try workouts.disableDuo(in: fresh)
        #expect(fresh.partner == nil)
        #expect(!fresh.sets.contains { $0.performedBy == .partner })
    }

    @Test("Duo timing is restored on relaunch")
    func restore() throws {
        let (_, bench, _) = try duoWorkout()
        try workouts.log(rows(bench, by: .me)[0], weightKg: 60, reps: 10, rir: nil, now: at(60))

        let relaunched = AppServices(context: ModelContext(container), defaults: defaults)
        _ = try relaunched.workouts.activeSession()
        #expect(relaunched.workouts.timer.partner == PartnerClock(name: "Alex", setStartedAt: at(60)))
    }

    // MARK: Separate numbers

    @Test("Partner sets never feed the user's summary or pre-fill")
    func partnerSetsStayApart() throws {
        let (session, bench, _) = try duoWorkout()
        let day = try #require(session.programDay)
        try workouts.log(rows(bench, by: .me)[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        try workouts.log(rows(bench, by: .partner)[0], weightKg: 40, reps: 12, rir: nil, now: at(100))

        let summary = try workouts.finish(session, now: at(1_800))
        #expect(summary.completedSets == 1)
        #expect(summary.volumeKg == 600)

        let exercise = try #require(bench.exercise)
        #expect(workouts.lastPerformance(of: exercise)?.sets == [PerformedSet(weightKg: 60, reps: 10)])
        let next = try workouts.start(day: day, now: at(90_000))
        let nextBench = try #require(next.orderedExercises.first)
        // One of three sets at the top: same weight, finish every set. The
        // partner's 12 reps at 40 kg change nothing.
        #expect(rows(nextBench, by: .me).map(\.weightKg) == [60, 60, 60])
        #expect(rows(nextBench, by: .me).map(\.targetReps) == [10, 10, 10])
    }

    @Test("A partner who keeps a history gets their sets saved and pre-filled")
    func partnerHistory() throws {
        let (session, bench, partner) = try duoWorkout(keepsHistory: true)
        let day = try #require(session.programDay)
        try workouts.log(rows(bench, by: .me)[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        let theirs = rows(bench, by: .partner)[0]
        try workouts.log(theirs, weightKg: 40, reps: 12, rir: nil, now: at(100))
        #expect(theirs.partner?.persistentModelID == partner.persistentModelID)
        try workouts.finish(session, now: at(1_800))

        let (_, nextBench, _) = try duoWorkout(day: day, startingAt: 90_000)
        // Their 12 reps are kept inside the 6–10 range.
        #expect(rows(nextBench, by: .partner).map(\.weightKg) == [40, 40, 40])
        #expect(rows(nextBench, by: .partner).map(\.targetReps) == [10, 10, 10])
        #expect(rows(nextBench, by: .me).map(\.weightKg) == [60, 60, 60])
    }

    @Test("A partner who keeps no history is not linked")
    func noPartnerHistory() throws {
        let (_, bench, partner) = try duoWorkout(keepsHistory: false)
        let theirs = rows(bench, by: .partner)[0]
        try workouts.log(theirs, weightKg: 40, reps: 12, rir: nil, now: at(100))
        #expect(theirs.partner == nil)
        #expect(partner.loggedSets.isEmpty)
    }

    @Test("Finishing a Duo workout tallies early and long hand-overs and rest in range")
    func duoSummary() throws {
        let (session, bench, _) = try duoWorkout()
        let mine = rows(bench, by: .me)
        let theirs = rows(bench, by: .partner)
        try workouts.log(mine[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        try workouts.log(theirs[0], weightKg: 40, reps: 12, rir: nil, now: at(100))
        try workouts.log(mine[1], weightKg: 60, reps: 10, rir: nil, now: at(300))
        try workouts.log(theirs[1], weightKg: 40, reps: 12, rir: nil, now: at(600))

        let summary = try workouts.finish(session, now: at(1_800))
        #expect(summary.duoSync == DuoSyncTally(finishedEarly: 1, ranLong: 1, measured: 2))
        #expect(summary.restedInRange == WorkoutSummary.RestShare(inRange: 1, measured: 1))
    }

    @Test("Partners need a unique name and can't be deleted mid-workout")
    func partnerRules() throws {
        #expect(throws: PartnerError.invalidName) {
            try services.partners.create(name: "   ", keepsHistory: false)
        }
        let (_, _, partner) = try duoWorkout()
        #expect(throws: PartnerError.duplicateName("Alex")) {
            try services.partners.create(name: "alex", keepsHistory: true)
        }
        #expect(throws: PartnerError.inActiveWorkout("Alex")) {
            try services.partners.delete(partner)
        }
    }

    // MARK: Rest suggestions

    /// A workout of bench sets only, resting exactly `rest` seconds between
    /// them ("Start set" makes rest exact).
    @discardableResult
    private func benchWorkout(on day: ProgramDay, startingAt start: TimeInterval, rest: TimeInterval) throws -> WorkoutSession {
        let session = try workouts.start(day: day, now: at(start))
        let bench = try #require(session.orderedExercises.first)
        var clock = start + 60
        for (index, row) in rows(bench, by: .me).enumerated() {
            if index > 0 {
                clock += rest
                workouts.startSet(now: at(clock))
                clock += 40
            }
            try workouts.log(row, weightKg: 60, reps: 8, rir: nil, now: at(clock))
        }
        try workouts.finish(session, now: at(clock + 600))
        return session
    }

    @Test("Three sessions of consistently longer rests suggest a new target; accepting sets it")
    func suggestionAccepted() throws {
        let day = try upperA()
        let slot = try #require(day.orderedExercises.first)
        #expect(slot.restRange == RestRange(min: 120, target: 180, max: 240))

        let first = try benchWorkout(on: day, startingAt: 0, rest: 200)
        #expect(services.restSuggestions.suggestions(after: first).isEmpty)
        try benchWorkout(on: day, startingAt: 100_000, rest: 200)
        let third = try benchWorkout(on: day, startingAt: 200_000, rest: 200)

        let pending = try #require(services.restSuggestions.suggestions(after: third).first)
        #expect(pending.slot.persistentModelID == slot.persistentModelID)
        #expect(pending.suggestion.message == "You usually rest 3:20 on Barbell Bench Press. Set target to 3:15?")

        try services.restSuggestions.accept(pending)
        #expect(slot.restRange == RestRange(min: 120, target: 195, max: 240))
        #expect(services.restSuggestions.suggestions(after: third).isEmpty)
    }

    @Test("A dismissed suggestion stays away until the target changes")
    func suggestionDismissed() throws {
        let day = try upperA()
        let slot = try #require(day.orderedExercises.first)
        var last: WorkoutSession?
        for index in 0..<3 {
            last = try benchWorkout(on: day, startingAt: Double(index) * 100_000, rest: 200)
        }
        let session = try #require(last)
        let pending = try #require(services.restSuggestions.suggestions(after: session).first)

        services.restSuggestions.dismiss(pending)
        #expect(services.restSuggestions.suggestions(after: session).isEmpty)
        #expect(slot.restTarget == 180)

        try services.programEditing.update(
            slot,
            sets: slot.targetSets,
            repRange: slot.repRange,
            restRange: RestRange(min: 120, target: 150, max: 240),
            loadIncrementKg: slot.loadIncrementKg
        )
        #expect(services.restSuggestions.suggestions(after: session).first?.suggestion.suggestedTarget == 195)
    }
}

private extension DuoModeTests {
    /// Discards `previous` so a new workout can start, then starts a Duo one.
    func duoWorkout(startingAt start: TimeInterval, discarding previous: WorkoutSession)
        throws -> (session: WorkoutSession, bench: SessionExercise, partner: Partner) {
        let day = try #require(previous.programDay)
        try workouts.discard(previous)
        return try duoWorkout(day: day, startingAt: start)
    }
}
