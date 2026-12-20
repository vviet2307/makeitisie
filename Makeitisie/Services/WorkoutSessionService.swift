import Foundation
import MakeitisieCore
import SwiftData

enum WorkoutSessionError: LocalizedError, Equatable {
    case sessionInProgress
    case sessionFinished
    case nothingLogged
    case noExercises
    case tooManySets
    case tooManyExercises
    case setNotInSession
    case invalidValue(String)

    var errorDescription: String? {
        switch self {
        case .sessionInProgress:
            "A workout is already in progress."
        case .sessionFinished:
            "This workout is already finished."
        case .nothingLogged:
            "No sets have been logged yet."
        case .noExercises:
            "This day has no exercises."
        case .tooManySets:
            "An exercise can have at most \(SetLoggingLimits.setsPerExercise.upperBound) sets."
        case .tooManyExercises:
            "A workout can have at most \(SetLoggingLimits.exercisesPerSession.upperBound) exercises."
        case .setNotInSession:
            "This set no longer belongs to a workout."
        case let .invalidValue(message):
            message
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .sessionInProgress: "Finish or discard it first."
        case .nothingLogged: "Log at least one set, or discard the workout."
        case .noExercises: "Add exercises to the day in the program editor."
        default: nil
        }
    }
}

/// Runs a lift workout: start from a program day, log sets, measure rest,
/// change exercises, finish (advance the program, mark attendance) or discard.
///
/// Planned set rows are stored from the start (`completedAt == nil`), so an
/// interrupted workout is restored exactly as it was. Every change is saved
/// immediately and atomically.
@MainActor
final class WorkoutSessionService {
    let timer: WorkoutTimerStore

    private let context: ModelContext
    private let sessions: WorkoutSessionRepository
    private let attendance: AttendanceRepository
    private let settings: SettingsRepository
    private let programEditing: ProgramEditingService

    init(
        context: ModelContext,
        sessions: WorkoutSessionRepository,
        attendance: AttendanceRepository,
        settings: SettingsRepository,
        programEditing: ProgramEditingService,
        timer: WorkoutTimerStore
    ) {
        self.context = context
        self.sessions = sessions
        self.attendance = attendance
        self.settings = settings
        self.programEditing = programEditing
        self.timer = timer
    }

    // MARK: - Lifecycle

    /// The workout in progress, if any. Also clears a leftover timer when
    /// there is no workout (e.g. the app was killed while finishing).
    func activeSession() throws -> WorkoutSession? {
        let session = try sessions.activeSession()
        if session == nil { timer.update(.idle) }
        return session
    }

    func lastPerformance(of exercise: Exercise) -> LastPerformance? {
        sessions.lastPerformance(of: exercise)
    }

    /// Creates the workout for `day` with every planned set pre-filled from
    /// the last time each exercise was done, and starts the clock.
    @discardableResult
    func start(day: ProgramDay, now: Date = .now) throws -> WorkoutSession {
        guard try sessions.activeSession() == nil else { throw WorkoutSessionError.sessionInProgress }
        let slots = day.orderedExercises.filter { $0.exercise != nil }
        guard !slots.isEmpty else { throw WorkoutSessionError.noExercises }

        let session = try context.saveChanges {
            let created = WorkoutSession(date: now, programName: day.program?.name ?? "", programDayName: day.name)
            created.startedAt = now
            context.insert(created)
            created.programDay = day

            for (index, slot) in slots.enumerated() {
                guard let exercise = slot.exercise else { continue }
                let sessionExercise = SessionExercise(
                    order: index,
                    repRange: slot.repRange,
                    restRange: slot.restRange,
                    loadIncrementKg: slot.loadIncrementKg
                )
                context.insert(sessionExercise)
                sessionExercise.session = created
                sessionExercise.exercise = exercise
                sessionExercise.plannedExercise = slot
                insertPlannedSets(count: slot.targetSets, into: sessionExercise, exercise: exercise)
            }
            return created
        }
        timer.update(.idle)
        return session
    }

    /// Ends the workout: unlogged rows and untouched exercises are dropped,
    /// the program moves to the day after the one trained, and the day counts
    /// as a lift day for attendance.
    @discardableResult
    func finish(_ session: WorkoutSession, now: Date = .now) throws -> WorkoutSummary {
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        guard session.sets.contains(where: { $0.isCompleted && $0.performedBy == .me }) else {
            throw WorkoutSessionError.nothingLogged
        }
        let startedAt = session.startedAt ?? session.date
        let summary = WorkoutSummary.make(exercises: summaryInputs(for: session), startedAt: startedAt, endedAt: now)

        try context.saveChanges {
            for sessionExercise in session.orderedExercises {
                let pending = sessionExercise.sets.filter { !$0.isCompleted }
                if pending.count == sessionExercise.sets.count {
                    context.delete(sessionExercise)
                } else {
                    pending.forEach { context.delete($0) }
                }
            }
            session.endedAt = now
            advanceProgram(after: session)
            try attendance.recordTraining(.lift, on: startedAt)
        }
        timer.update(.idle)
        return summary
    }

    /// Deletes the workout and everything logged in it.
    func discard(_ session: WorkoutSession) throws {
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        try context.saveChanges { context.delete(session) }
        timer.update(.idle)
    }

    // MARK: - Sets

    /// Logs a planned set, or corrects one already logged. A newly logged set
    /// records when it happened and the rest before it, carries a changed
    /// weight forward to the next planned rows, and starts the rest timer.
    func log(_ set: LoggedSet, weightKg: Double, reps: Int, rir: Int?, now: Date = .now) throws {
        guard let sessionExercise = set.sessionExercise, let session = sessionExercise.session else {
            throw WorkoutSessionError.setNotInSession
        }
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        try validate(weightKg: weightKg, reps: reps, rir: rir)

        let isNew = !set.isCompleted
        let previousWeight = set.weightKg

        try context.saveChanges {
            set.weightKg = weightKg
            set.achievedReps = reps
            set.rir = rir
            guard isNew else { return }

            let measurement = RestMeasurement.measure(
                completedAt: now,
                reps: reps,
                setStartedAt: timer.phase.setStartedAt,
                previousCompletedAt: latestCompletion(in: session, excluding: set, before: now)
            )
            set.completedAt = now
            set.restBefore = measurement.restBefore
            set.restStatus = measurement.restBefore.map { sessionExercise.restRange.status(forRestSeconds: $0) }
            set.setDuration = measurement.setDuration
            carryWeightForward(after: set, in: sessionExercise, from: previousWeight, to: weightKg)
        }

        if isNew {
            startRestTimer(after: set, in: session, now: now)
        }
    }

    /// Turns a logged set back into a planned one.
    func unlog(_ set: LoggedSet) throws {
        guard let completedAt = set.completedAt else { return }
        try context.saveChanges {
            if let achievedReps = set.achievedReps {
                set.targetReps = achievedReps
            }
            set.achievedReps = nil
            set.rir = nil
            set.completedAt = nil
            set.restBefore = nil
            set.restStatus = nil
            set.setDuration = nil
        }
        if timer.phase.restTimer?.startedAt == completedAt {
            timer.update(.idle)
        }
        if let session = set.sessionExercise?.session {
            refreshRestTimer(in: session)
        }
    }

    /// Adds a planned row copying the exercise's last row.
    @discardableResult
    func addSet(to sessionExercise: SessionExercise) throws -> LoggedSet {
        try ensureEditable(sessionExercise.session)
        let rows = sessionExercise.orderedSets.filter { $0.performedBy == .me }
        guard rows.count < SetLoggingLimits.setsPerExercise.upperBound else { throw WorkoutSessionError.tooManySets }
        let template = rows.last

        let added = try context.saveChanges {
            let set = LoggedSet(
                setIndex: rows.count,
                weightKg: template?.weightKg ?? 0,
                targetReps: template?.achievedReps ?? template?.targetReps ?? sessionExercise.repMin
            )
            context.insert(set)
            set.sessionExercise = sessionExercise
            set.exercise = sessionExercise.exercise
            reindex(rows)
            return set
        }
        if let session = sessionExercise.session {
            refreshRestTimer(in: session)
        }
        return added
    }

    func removeSet(_ set: LoggedSet) throws {
        guard let sessionExercise = set.sessionExercise else { throw WorkoutSessionError.setNotInSession }
        try ensureEditable(sessionExercise.session)
        let remaining = sessionExercise.orderedSets.filter {
            $0.performedBy == .me && $0.persistentModelID != set.persistentModelID
        }
        let completedAt = set.completedAt
        let session = sessionExercise.session
        try context.saveChanges {
            context.delete(set)
            reindex(remaining)
        }
        if let completedAt, timer.phase.restTimer?.startedAt == completedAt {
            timer.update(.idle)
        }
        if let session {
            refreshRestTimer(in: session)
        }
    }

    // MARK: - Timer

    /// Ends the rest now and times the set (exact rest and set duration).
    func startSet(now: Date = .now) {
        timer.update(timer.phase.startingSet(at: now))
    }

    /// Live Activity "Skip rest": "Start set", but only while resting, so a
    /// leftover Lock Screen button cannot start a set out of nowhere.
    func skipRest(now: Date = .now) {
        guard timer.phase.restTimer != nil else { return }
        startSet(now: now)
    }

    func extendRest() {
        guard var rest = timer.phase.restTimer else { return }
        rest.extend()
        timer.update(.resting(rest))
    }

    func shortenRest() {
        guard var rest = timer.phase.restTimer else { return }
        rest.shorten()
        timer.update(.resting(rest))
    }

    func dismissTimer() {
        timer.update(.idle)
    }

    // MARK: - Exercises

    @discardableResult
    func addExercise(_ exercise: Exercise, to session: WorkoutSession, alsoAddToProgram: Bool) throws -> SessionExercise {
        try ensureEditable(session)
        let current = session.orderedExercises
        guard current.count < SetLoggingLimits.exercisesPerSession.upperBound else {
            throw WorkoutSessionError.tooManyExercises
        }
        let defaults = try settings.current().trainingDefaults

        let added = try context.saveChanges {
            var slot: PlannedExercise?
            if alsoAddToProgram, let day = session.programDay {
                slot = try programEditing.insertPlannedExercise(exercise, into: day)
            }
            let sessionExercise = SessionExercise(
                order: current.count,
                repRange: slot?.repRange ?? TrainingDefaults.repRange(for: exercise.category),
                restRange: slot?.restRange ?? defaults.restRange(for: exercise.category),
                loadIncrementKg: slot?.loadIncrementKg
                    ?? defaults.loadIncrementKg(for: exercise.category, primaryMuscle: exercise.primaryMuscle)
            )
            context.insert(sessionExercise)
            sessionExercise.session = session
            sessionExercise.exercise = exercise
            sessionExercise.plannedExercise = slot
            exercise.isArchived = false
            current.renumber()
            insertPlannedSets(
                count: slot?.targetSets ?? TrainingDefaults.defaultSetCount,
                into: sessionExercise,
                exercise: exercise
            )
            return sessionExercise
        }
        refreshRestTimer(in: session)
        return added
    }

    /// Removes the exercise and its sets (logged ones included) from the
    /// workout, and optionally its slot from the program.
    func removeExercise(_ sessionExercise: SessionExercise, alsoRemoveFromProgram: Bool) throws {
        guard let session = sessionExercise.session else { throw WorkoutSessionError.setNotInSession }
        try ensureEditable(session)
        let remaining = session.orderedExercises.filter { $0.persistentModelID != sessionExercise.persistentModelID }

        try context.saveChanges {
            if alsoRemoveFromProgram, let slot = sessionExercise.plannedExercise {
                try programEditing.deletePlannedExercise(slot)
            }
            context.delete(sessionExercise)
            remaining.renumber()
        }
        refreshRestTimer(in: session)
    }

    /// Swaps the exercise for the rest of the workout. Logged sets keep the
    /// exercise they were done with; planned rows are re-filled from the new
    /// exercise's history.
    func swapExercise(_ sessionExercise: SessionExercise, with exercise: Exercise, alsoUpdateProgram: Bool) throws {
        try ensureEditable(sessionExercise.session)
        let defaults = try settings.current().trainingDefaults
        let categoryChanged = sessionExercise.exercise?.category != exercise.category

        try context.saveChanges {
            if alsoUpdateProgram, let slot = sessionExercise.plannedExercise {
                try programEditing.applyReplacement(slot, with: exercise)
                sessionExercise.repRange = slot.repRange
                sessionExercise.restRange = slot.restRange
                sessionExercise.loadIncrementKg = slot.loadIncrementKg
            } else if categoryChanged {
                sessionExercise.repRange = TrainingDefaults.repRange(for: exercise.category)
                sessionExercise.restRange = defaults.restRange(for: exercise.category)
                sessionExercise.loadIncrementKg = defaults.loadIncrementKg(
                    for: exercise.category,
                    primaryMuscle: exercise.primaryMuscle
                )
            }
            sessionExercise.exercise = exercise
            sessionExercise.isSessionSwap = sessionExercise.plannedExercise.map {
                $0.exercise?.persistentModelID != exercise.persistentModelID
            } ?? false
            exercise.isArchived = false
            refillPlannedSets(of: sessionExercise, with: exercise)
        }
        if let session = sessionExercise.session {
            refreshRestTimer(in: session)
        }
    }

    func moveExercises(
        in session: WorkoutSession,
        fromOffsets source: IndexSet,
        toOffset destination: Int,
        alsoUpdateProgram: Bool
    ) throws {
        let reordered = session.orderedExercises.moving(fromOffsets: source, toOffset: destination)
        try setExerciseOrder(reordered, in: session, alsoUpdateProgram: alsoUpdateProgram)
    }

    /// Applies a complete new order. Exercises missing from `ordered` keep
    /// their relative order after the listed ones.
    func setExerciseOrder(_ ordered: [SessionExercise], in session: WorkoutSession, alsoUpdateProgram: Bool) throws {
        try ensureEditable(session)
        let sessionID = session.persistentModelID
        let listed = ordered.filter { $0.session?.persistentModelID == sessionID }
        let listedIDs = Set(listed.map(\.persistentModelID))
        let reordered = listed + session.orderedExercises.filter { !listedIDs.contains($0.persistentModelID) }
        try context.saveChanges {
            reordered.renumber()
            if alsoUpdateProgram, let day = session.programDay {
                programEditing.applyOrder(reordered.compactMap(\.plannedExercise), to: day)
            }
        }
        refreshRestTimer(in: session)
    }

    // MARK: - Helpers

    private func ensureEditable(_ session: WorkoutSession?) throws {
        guard let session else { throw WorkoutSessionError.setNotInSession }
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
    }

    private func validate(weightKg: Double, reps: Int, rir: Int?) throws {
        guard weightKg.isFinite, (0...WeightStepper.maximumKilograms).contains(weightKg) else {
            throw WorkoutSessionError.invalidValue("Weight must be between 0 and \(Int(WeightStepper.maximumKilograms)) kg.")
        }
        guard SetLoggingLimits.reps.contains(reps) else {
            throw WorkoutSessionError.invalidValue(
                "Reps must be \(SetLoggingLimits.reps.lowerBound)–\(SetLoggingLimits.reps.upperBound)."
            )
        }
        if let rir, !SetLoggingLimits.rir.contains(rir) {
            throw WorkoutSessionError.invalidValue(
                "RIR must be \(SetLoggingLimits.rir.lowerBound)–\(SetLoggingLimits.rir.upperBound)."
            )
        }
    }

    private func insertPlannedSets(count: Int, into sessionExercise: SessionExercise, exercise: Exercise) {
        let history = sessions.lastPerformance(of: exercise)?.sets ?? []
        let rows = SetPrefill.rows(count: count, repRange: sessionExercise.repRange, lastPerformance: history)
        for (index, row) in rows.enumerated() {
            let set = LoggedSet(setIndex: index, weightKg: row.weightKg, targetReps: row.targetReps)
            context.insert(set)
            set.sessionExercise = sessionExercise
            set.exercise = exercise
        }
    }

    private func refillPlannedSets(of sessionExercise: SessionExercise, with exercise: Exercise) {
        let pending = sessionExercise.orderedSets.filter { !$0.isCompleted && $0.performedBy == .me }
        let history = sessions.lastPerformance(of: exercise)?.sets ?? []
        let rows = SetPrefill.rows(count: pending.count, repRange: sessionExercise.repRange, lastPerformance: history)
        for (set, row) in zip(pending, rows) {
            set.weightKg = row.weightKg
            set.targetReps = row.targetReps
            set.exercise = exercise
        }
    }

    /// When the user changes the weight while logging, later planned rows
    /// that still had the old weight follow along.
    private func carryWeightForward(after set: LoggedSet, in sessionExercise: SessionExercise, from oldWeight: Double, to newWeight: Double) {
        guard abs(oldWeight - newWeight) > 0.000_1 else { return }
        for later in sessionExercise.orderedSets
        where later.performedBy == .me && !later.isCompleted && later.setIndex > set.setIndex
            && abs(later.weightKg - oldWeight) < 0.000_1 {
            later.weightKg = newWeight
        }
    }

    private func latestCompletion(in session: WorkoutSession, excluding set: LoggedSet, before date: Date) -> Date? {
        session.sets
            .filter { $0.performedBy == .me && $0.persistentModelID != set.persistentModelID }
            .compactMap(\.completedAt)
            .filter { $0 <= date }
            .max()
    }

    /// Rests toward the next planned set. No timer after the last set.
    private func startRestTimer(after set: LoggedSet, in session: WorkoutSession, now: Date) {
        guard let next = nextPlannedSet(after: set, in: session), let nextExercise = next.sessionExercise else {
            timer.update(.idle)
            return
        }
        timer.update(.resting(RestTimer(
            startedAt: now,
            range: nextExercise.restRange,
            exerciseName: nextExercise.exercise?.name ?? "Next set",
            nextSet: plan(for: next, in: nextExercise)
        )))
    }

    /// Keeps a running rest pointed at the right next set after the
    /// workout's sets or exercises change (shown on the Lock Screen). The
    /// countdown itself is left alone.
    private func refreshRestTimer(in session: WorkoutSession) {
        guard var rest = timer.phase.restTimer else { return }
        let restingAfter = session.sets.first { $0.performedBy == .me && $0.completedAt == rest.startedAt }
        if let next = nextPlannedSet(after: restingAfter, in: session), let nextExercise = next.sessionExercise {
            rest.exerciseName = nextExercise.exercise?.name ?? rest.exerciseName
            rest.nextSet = plan(for: next, in: nextExercise)
        } else {
            rest.nextSet = nil
        }
        timer.update(.resting(rest))
    }

    /// The next row of the same exercise as `logged`, else the first planned
    /// row of the workout.
    private func nextPlannedSet(after logged: LoggedSet?, in session: WorkoutSession) -> LoggedSet? {
        let pending = session.orderedExercises.flatMap { sessionExercise in
            sessionExercise.orderedSets.filter { !$0.isCompleted && $0.performedBy == .me }
        }
        let sameExercise = logged.flatMap { reference in
            pending.first {
                $0.sessionExercise?.persistentModelID == reference.sessionExercise?.persistentModelID
                    && $0.setIndex > reference.setIndex
            }
        }
        return sameExercise ?? pending.first
    }

    /// "Set 2 of 3 · 80 kg × 8" for a planned row.
    private func plan(for set: LoggedSet, in sessionExercise: SessionExercise) -> SetPlan {
        let rows = sessionExercise.orderedSets.filter { $0.performedBy == .me }
        let index = rows.firstIndex { $0.persistentModelID == set.persistentModelID } ?? set.setIndex
        return SetPlan(number: index + 1, count: rows.count, weightKg: set.weightKg, reps: set.targetReps)
    }

    private func reindex(_ sets: [LoggedSet]) {
        for (index, set) in sets.enumerated() where set.setIndex != index {
            set.setIndex = index
        }
    }

    private func advanceProgram(after session: WorkoutSession) {
        guard let day = session.programDay, let program = day.program else { return }
        let days = program.orderedDays
        guard let index = days.firstIndex(where: { $0.persistentModelID == day.persistentModelID }) else { return }
        program.nextDayIndex = (index + 1) % days.count
    }

    private func summaryInputs(for session: WorkoutSession) -> [WorkoutSummary.ExerciseInput] {
        var inputs: [WorkoutSummary.ExerciseInput] = []
        for sessionExercise in session.orderedExercises {
            for set in sessionExercise.orderedSets where set.isCompleted && set.performedBy == .me && !set.isWarmup {
                let name = set.exercise?.name ?? sessionExercise.exercise?.name ?? "Exercise"
                let performed = PerformedSet(weightKg: set.weightKg, reps: set.achievedReps ?? 0, rir: set.rir)
                if let last = inputs.indices.last, inputs[last].name == name {
                    inputs[last].sets.append(performed)
                } else {
                    inputs.append(WorkoutSummary.ExerciseInput(name: name, sets: [performed]))
                }
            }
        }
        return inputs
    }
}
