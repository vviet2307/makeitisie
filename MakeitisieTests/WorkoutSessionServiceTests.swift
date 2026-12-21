import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Lift workouts against an in-memory store seeded with the default program
/// (Upper A starts with Barbell Bench Press, 3 × 6–10, rest 2:00–4:00).
@MainActor
@Suite("Workout sessions")
struct WorkoutSessionServiceTests {
    private let container: ModelContainer
    private let services: AppServices
    private let timerDefaults: UserDefaults
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        timerDefaults = try #require(UserDefaults(suiteName: "WorkoutSessionServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: timerDefaults)
        try services.seedIfNeeded()
    }

    private var workouts: WorkoutSessionService { services.workouts }

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    private func activeProgram() throws -> Program {
        try #require(try services.programs.activeProgram())
    }

    private func nextDay() throws -> ProgramDay {
        try #require(try activeProgram().nextDay)
    }

    private func names(_ session: WorkoutSession) -> [String] {
        session.orderedExercises.compactMap { $0.exercise?.name }
    }

    @Test("Starting copies the day's plan into planned rows and starts the clock")
    func start() throws {
        let day = try nextDay()
        let session = try workouts.start(day: day, now: t0)

        #expect(session.startedAt == t0)
        #expect(session.programDayName == "Upper A")
        #expect(session.programName == DefaultProgram.name)
        #expect(session.programDay?.persistentModelID == day.persistentModelID)

        let slots = day.orderedExercises
        #expect(session.orderedExercises.count == slots.count)
        for (sessionExercise, slot) in zip(session.orderedExercises, slots) {
            #expect(sessionExercise.exercise?.persistentModelID == slot.exercise?.persistentModelID)
            #expect(sessionExercise.plannedExercise?.persistentModelID == slot.persistentModelID)
            #expect(sessionExercise.repRange == slot.repRange)
            #expect(sessionExercise.restRange == slot.restRange)
            #expect(sessionExercise.orderedSets.map(\.setIndex) == Array(0..<slot.targetSets))
            #expect(sessionExercise.sets.allSatisfy { !$0.isCompleted && $0.weightKg == 0 && $0.targetReps == slot.repMin })
        }
        #expect(try workouts.activeSession()?.persistentModelID == session.persistentModelID)
    }

    @Test("Only one workout can be in progress")
    func singleActiveSession() throws {
        let day = try nextDay()
        try workouts.start(day: day, now: t0)
        #expect(throws: WorkoutSessionError.sessionInProgress) {
            _ = try workouts.start(day: day, now: at(10))
        }
    }

    @Test("Logging records the set, its rest, carries the weight forward and starts the rest timer")
    func logging() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        let rows = bench.orderedSets

        try workouts.log(rows[0], weightKg: 60, reps: 10, rir: 2, now: at(60))
        #expect(rows[0].completedAt == at(60))
        #expect(rows[0].achievedReps == 10)
        #expect(rows[0].rir == 2)
        #expect(rows[0].restBefore == nil)
        #expect(rows[1].weightKg == 60)
        #expect(rows[2].weightKg == 60)

        let rest = try #require(workouts.timer.phase.restTimer)
        #expect(rest.startedAt == at(60))
        #expect(rest.range == bench.restRange)

        // "Start set" makes rest and set duration exact.
        workouts.startSet(now: at(250))
        try workouts.log(rows[1], weightKg: 60, reps: 9, rir: nil, now: at(290))
        #expect(rows[1].restBefore == 190)
        #expect(rows[1].setDuration == 40)
        #expect(rows[1].restStatus == .inRange)

        // Correcting a logged set keeps its timing.
        try workouts.log(rows[0], weightKg: 62.5, reps: 8, rir: nil, now: at(500))
        #expect(rows[0].completedAt == at(60))
        #expect(rows[0].weightKg == 62.5)
        #expect(rows[0].achievedReps == 8)
    }

    @Test("Undoing a set makes it planned again and stops its rest timer")
    func unlog() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let row = try #require(session.orderedExercises.first?.orderedSets.first)
        try workouts.log(row, weightKg: 40, reps: 7, rir: 1, now: at(60))
        try workouts.unlog(row)

        #expect(!row.isCompleted)
        #expect(row.achievedReps == nil)
        #expect(row.rir == nil)
        #expect(row.targetReps == 7)
        #expect(workouts.timer.phase == .idle)
    }

    @Test("Invalid values are rejected without changing the set")
    func validation() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let row = try #require(session.orderedExercises.first?.orderedSets.first)
        #expect(throws: WorkoutSessionError.self) {
            try workouts.log(row, weightKg: 60, reps: 101, rir: nil, now: at(60))
        }
        #expect(throws: WorkoutSessionError.self) {
            try workouts.log(row, weightKg: -1, reps: 5, rir: nil, now: at(60))
        }
        #expect(throws: WorkoutSessionError.self) {
            try workouts.log(row, weightKg: 60, reps: 5, rir: 9, now: at(60))
        }
        #expect(!row.isCompleted)
    }

    @Test("The next workout pre-fills the progression suggestion: same weight, a rep more per set")
    func prefillFromHistory() throws {
        let day = try nextDay()
        let first = try workouts.start(day: day, now: t0)
        let bench = try #require(first.orderedExercises.first)
        for (index, row) in bench.orderedSets.enumerated() {
            try workouts.log(row, weightKg: 60, reps: 10 - index, rir: nil, now: at(Double(index) * 200 + 60))
        }
        try workouts.finish(first, now: at(3_600))

        let second = try workouts.start(day: day, now: at(90_000))
        let rows = try #require(second.orderedExercises.first).orderedSets
        #expect(rows.map(\.weightKg) == [60, 60, 60])
        // 10, 9, 8 inside 6–10: one more rep each, capped at the top.
        #expect(rows.map(\.targetReps) == [10, 10, 9])

        let exercise = try #require(bench.exercise)
        let last = try #require(workouts.lastPerformance(of: exercise))
        #expect(last.date == at(3_600))
        #expect(last.sets.map(\.reps) == [10, 9, 8])
    }

    @Test("Finishing drops unlogged rows, advances the program and marks attendance")
    func finish() throws {
        let program = try activeProgram()
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        try workouts.log(bench.orderedSets[0], weightKg: 60, reps: 10, rir: nil, now: at(60))

        let summary = try workouts.finish(session, now: at(1_800))
        #expect(summary.completedSets == 1)
        #expect(summary.volumeKg == 600)
        #expect(summary.duration == 1_800)
        #expect(summary.exercises.map(\.name) == ["Barbell Bench Press"])

        #expect(session.endedAt == at(1_800))
        #expect(session.orderedExercises.count == 1)
        #expect(session.sets.count == 1)
        #expect(program.nextDay?.name == "Lower A")
        #expect(try workouts.activeSession() == nil)
        #expect(workouts.timer.phase == .idle)

        let attendance = try container.mainContext.fetch(FetchDescriptor<AttendanceDay>())
        #expect(attendance.count == 1)
        #expect(attendance.first?.status == .went)
        #expect(attendance.first?.kind == .lift)
    }

    @Test("A workout with nothing logged can't be finished but can be discarded")
    func discard() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        #expect(throws: WorkoutSessionError.nothingLogged) {
            _ = try workouts.finish(session, now: at(60))
        }
        try workouts.discard(session)

        #expect(try workouts.activeSession() == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WorkoutSession>()) == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<LoggedSet>()) == 0)
        #expect(try activeProgram().nextDay?.name == "Upper A")
    }

    @Test("Adding and removing sets keeps set numbers contiguous")
    func addAndRemoveSets() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        try workouts.log(bench.orderedSets[2], weightKg: 70, reps: 6, rir: nil, now: at(60))

        let added = try workouts.addSet(to: bench)
        #expect(added.setIndex == 3)
        #expect(added.weightKg == 70)
        #expect(added.targetReps == 6)

        try workouts.removeSet(bench.orderedSets[0])
        #expect(bench.orderedSets.map(\.setIndex) == [0, 1, 2])
    }

    @Test("Swapping for this workout leaves the program alone; swapping in the program updates the slot")
    func swap() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let first = try #require(session.orderedExercises.first)
        let slot = try #require(first.plannedExercise)
        let originalID = try #require(slot.exercise).persistentModelID
        let replacement = try services.exercises.create(
            name: "Machine Chest Press",
            primaryMuscle: .chest,
            equipment: .machine,
            category: .accessoryCompound
        )

        try workouts.swapExercise(first, with: replacement, alsoUpdateProgram: false)
        #expect(first.exercise?.name == "Machine Chest Press")
        #expect(first.isSessionSwap)
        #expect(first.restRange == TrainingDefaults.evidenceBased.restRange(for: .accessoryCompound))
        #expect(first.sets.allSatisfy { $0.exercise?.persistentModelID == replacement.persistentModelID })
        #expect(slot.exercise?.persistentModelID == originalID)

        try workouts.swapExercise(first, with: replacement, alsoUpdateProgram: true)
        #expect(slot.exercise?.persistentModelID == replacement.persistentModelID)
        #expect(slot.repRange == TrainingDefaults.repRange(for: .accessoryCompound))
        #expect(!first.isSessionSwap)
    }

    @Test("Adding and removing exercises can also change the program")
    func addAndRemoveExercises() throws {
        let day = try nextDay()
        let slotCount = day.exercises.count
        let session = try workouts.start(day: day, now: t0)
        let curl = try services.exercises.create(
            name: "Preacher Curl",
            primaryMuscle: .biceps,
            equipment: .machine,
            category: .isolation
        )

        let added = try workouts.addExercise(curl, to: session, alsoAddToProgram: true)
        #expect(added.order == slotCount)
        #expect(added.sets.count == TrainingDefaults.defaultSetCount)
        #expect(day.exercises.count == slotCount + 1)
        #expect(day.orderedExercises.last?.exercise?.name == "Preacher Curl")

        try workouts.removeExercise(added, alsoRemoveFromProgram: false)
        #expect(day.exercises.count == slotCount + 1)

        let last = try #require(session.orderedExercises.last)
        try workouts.removeExercise(last, alsoRemoveFromProgram: true)
        #expect(session.orderedExercises.count == slotCount - 1)
        #expect(day.exercises.count == slotCount)
        #expect(day.orderedExercises.map(\.order) == Array(0..<slotCount))
    }

    @Test("Reordering can be applied to the program")
    func reorder() throws {
        let day = try nextDay()
        let session = try workouts.start(day: day, now: t0)
        let expected = names(session).moving(fromOffsets: IndexSet(integer: 0), toOffset: 3)

        try workouts.moveExercises(in: session, fromOffsets: IndexSet(integer: 0), toOffset: 3, alsoUpdateProgram: false)
        #expect(names(session) == expected)
        #expect(day.orderedExercises.first?.exercise?.name == "Barbell Bench Press")

        try workouts.moveExercises(in: session, fromOffsets: IndexSet(integer: 0), toOffset: 0, alsoUpdateProgram: true)
        #expect(day.orderedExercises.compactMap { $0.exercise?.name } == expected)
    }

    @Test("An interrupted workout and its rest timer are restored on relaunch")
    func restore() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let row = try #require(session.orderedExercises.first?.orderedSets.first)
        try workouts.log(row, weightKg: 50, reps: 8, rir: nil, now: at(60))

        let relaunched = AppServices(context: ModelContext(container), defaults: timerDefaults)
        let restored = try #require(try relaunched.workouts.activeSession())
        #expect(restored.sets.filter(\.isCompleted).count == 1)
        #expect(restored.sets.count == session.sets.count)
        #expect(relaunched.workouts.timer.phase.restTimer?.startedAt == at(60))
    }

    @Test("+15 s, −15 s and closing the timer")
    func timerControls() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let row = try #require(session.orderedExercises.first?.orderedSets.first)
        try workouts.log(row, weightKg: 50, reps: 8, rir: nil, now: at(60))

        workouts.extendRest()
        #expect(workouts.timer.phase.restTimer?.extraSeconds == RestTimer.extensionStepSeconds)
        workouts.shortenRest()
        workouts.shortenRest()
        #expect(workouts.timer.phase.restTimer?.extraSeconds == -RestTimer.extensionStepSeconds)
        workouts.dismissTimer()
        #expect(workouts.timer.phase == .idle)
    }

    @Test("A rest names the next set and its load")
    func restNamesNextSet() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let exercises = session.orderedExercises
        let bench = try #require(exercises.first)
        let rows = bench.orderedSets
        try workouts.log(rows[0], weightKg: 60, reps: 10, rir: nil, now: at(60))

        let rest = try #require(workouts.timer.phase.restTimer)
        #expect(rest.exerciseName == bench.exercise?.name)
        #expect(rest.nextSet == SetPlan(number: 2, count: rows.count, weightKg: 60, reps: rows[1].targetReps))

        // After an exercise's last set, the rest leads into the next exercise.
        for (index, row) in rows.enumerated().dropFirst() {
            try workouts.log(row, weightKg: 60, reps: 10, rir: nil, now: at(60 + 200 * Double(index)))
        }
        let second = exercises[1]
        let afterLast = try #require(workouts.timer.phase.restTimer)
        #expect(afterLast.exerciseName == second.exercise?.name)
        #expect(afterLast.range == second.restRange)
        #expect(afterLast.nextSet?.number == 1)
        #expect(afterLast.nextSet?.count == second.orderedSets.count)
    }

    @Test("A weight changed during the rest shows on the Lock Screen before the set is logged")
    func restFollowsDraft() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        let rows = bench.orderedSets
        try workouts.log(rows[0], weightKg: 625, reps: 6, rir: nil, now: at(60))
        let before = try #require(workouts.timer.phase.restTimer)
        #expect(before.nextSet?.weightKg == 625)

        workouts.showDraft(weightKg: 62.5, reps: 8, for: rows[1])
        let after = try #require(workouts.timer.phase.restTimer)
        #expect(after.nextSet == SetPlan(number: 2, count: rows.count, weightKg: 62.5, reps: 8))
        #expect(after.startedAt == before.startedAt)
        #expect(rows[1].weightKg == 625, "The plan itself changes only when the set is logged")

        // Editing a later set leaves the next one as planned.
        workouts.showDraft(weightKg: 40, reps: 5, for: rows[2])
        #expect(workouts.timer.phase.restTimer?.nextSet == before.nextSet)
    }

    @Test("Editing the workout mid-rest keeps the rest pointed at the next set")
    func restFollowsEdits() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        let plannedCount = bench.orderedSets.count
        try workouts.log(bench.orderedSets[0], weightKg: 60, reps: 10, rir: nil, now: at(60))

        try workouts.addSet(to: bench)
        #expect(workouts.timer.phase.restTimer?.nextSet?.count == plannedCount + 1)

        // Without bench sets left, the rest moves on to the next exercise;
        // the countdown itself is untouched.
        for set in bench.orderedSets where !set.isCompleted {
            try workouts.removeSet(set)
        }
        let next = session.orderedExercises[1]
        let rest = try #require(workouts.timer.phase.restTimer)
        #expect(rest.exerciseName == next.exercise?.name)
        #expect(rest.nextSet?.number == 1)
        #expect(rest.startedAt == at(60))
        #expect(rest.range == bench.restRange)
    }

    @Test("Skip rest starts the set only while resting, keeping what the set is")
    func skipRest() throws {
        let session = try workouts.start(day: try nextDay(), now: t0)
        let bench = try #require(session.orderedExercises.first)
        workouts.skipRest(now: at(10))
        #expect(workouts.timer.phase == .idle)

        try workouts.log(bench.orderedSets[0], weightKg: 60, reps: 10, rir: nil, now: at(60))
        let rest = try #require(workouts.timer.phase.restTimer)
        workouts.skipRest(now: at(200))
        let set = try #require(workouts.timer.phase.setTimer)
        #expect(set.startedAt == at(200))
        #expect(set.exerciseName == rest.exerciseName)
        #expect(set.plan == rest.nextSet)

        // A second tap (e.g. from an outdated Lock Screen) changes nothing.
        workouts.skipRest(now: at(230))
        #expect(workouts.timer.phase.setStartedAt == at(200))
    }

    @Test("Every timer change is reported with the state before it")
    func timerChangesAreReported() throws {
        let recorder = TimerChangeRecorder()
        workouts.timer.onChange = { previous, current in
            recorder.record(previous, current)
        }
        let session = try workouts.start(day: try nextDay(), now: t0)
        let row = try #require(session.orderedExercises.first?.orderedSets.first)

        try workouts.log(row, weightKg: 50, reps: 8, rir: nil, now: at(60))
        workouts.extendRest()
        workouts.startSet(now: at(250))
        workouts.dismissTimer()

        #expect(recorder.changes.count == 4)
        #expect(recorder.changes.map { $0.current.startsNewRest(after: $0.previous) } == [true, false, false, false])
        #expect(recorder.changes.first?.previous == .idle)
        #expect(recorder.changes.last?.current == .idle)
    }
}

@MainActor
private final class TimerChangeRecorder {
    private(set) var changes: [(previous: WorkoutTimerState, current: WorkoutTimerState)] = []

    func record(_ previous: WorkoutTimerState, _ current: WorkoutTimerState) {
        changes.append((previous, current))
    }
}
