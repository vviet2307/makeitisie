import Foundation
import MakeitisieCore
import SwiftData

enum WorkoutSessionError: LocalizedError, Equatable {
    case sessionInProgress
    case cardioInProgress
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
        case .cardioInProgress:
            "A cardio session is in progress."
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
        case .sessionInProgress, .cardioInProgress: "Finish or discard it first."
        case .nothingLogged: "Log at least one set, or discard the workout."
        case .noExercises: "Add exercises to the day in the program editor."
        default: nil
        }
    }
}

/// Runs a lift workout: start from a program day, log sets, measure rest,
/// change exercises, train in Duo mode, finish (advance the program, mark
/// attendance) or discard.
///
/// Planned set rows are stored from the start (`completedAt == nil`), so an
/// interrupted workout is restored exactly as it was. The user's rows are
/// pre-filled from the progression engine's suggestion (or the last
/// performance when it has none). Every change is saved immediately and
/// atomically.
///
/// Duo mode adds a partner row next to each of the user's rows (same
/// `setIndex`). Partner rows never feed the user's pre-fill, rest data or
/// summary; they are linked to the partner's profile only when the partner
/// keeps a history.
@MainActor
final class WorkoutSessionService {
    let timer: WorkoutTimerStore

    private let context: ModelContext
    private let sessions: WorkoutSessionRepository
    private let attendance: AttendanceRepository
    private let settings: SettingsRepository
    private let programEditing: ProgramEditingService
    private let progression: ProgressionService
    /// Only one session runs at a time: a lift workout can't start during
    /// cardio.
    private let cardioSessions: CardioRepository?

    init(
        context: ModelContext,
        sessions: WorkoutSessionRepository,
        attendance: AttendanceRepository,
        settings: SettingsRepository,
        programEditing: ProgramEditingService,
        progression: ProgressionService,
        timer: WorkoutTimerStore,
        cardioSessions: CardioRepository? = nil
    ) {
        self.context = context
        self.cardioSessions = cardioSessions
        self.sessions = sessions
        self.attendance = attendance
        self.settings = settings
        self.programEditing = programEditing
        self.progression = progression
        self.timer = timer
    }

    // MARK: - Lifecycle

    /// The workout in progress, if any. Also clears a leftover timer when
    /// there is no workout (e.g. the app was killed while finishing), and
    /// keeps Duo timing in step with the workout.
    func activeSession() throws -> WorkoutSession? {
        let session = try sessions.activeSession()
        if let session {
            syncDuoClock(with: session)
        } else {
            timer.reset()
        }
        return session
    }

    func lastPerformance(of exercise: Exercise) -> LastPerformance? {
        sessions.lastPerformance(of: exercise)
    }

    /// Creates the workout for `day` with every planned set pre-filled from
    /// each exercise's progression suggestion, and starts the clock.
    @discardableResult
    func start(day: ProgramDay, now: Date = .now) throws -> WorkoutSession {
        guard try sessions.activeSession() == nil else { throw WorkoutSessionError.sessionInProgress }
        guard try cardioSessions?.activeSession() == nil else { throw WorkoutSessionError.cardioInProgress }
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
        timer.reset()
        return session
    }

    /// The time of the last logged set when the workout looks forgotten;
    /// finishing then keeps the idle hours out of its duration.
    func forgottenEnd(of session: WorkoutSession, now: Date = .now) -> Date? {
        WorkoutEnd.forgottenEnd(lastSetAt: session.sets.compactMap(\.completedAt).max(), now: now)
    }

    /// Ends the workout: unlogged rows and untouched exercises are dropped,
    /// the program moves to the day after the one trained, and the day counts
    /// as a lift day for attendance. The summary lists personal records and
    /// the exercises to load heavier next time.
    ///
    /// - Parameter now: When it ended; see `forgottenEnd(of:now:)`.
    @discardableResult
    func finish(_ session: WorkoutSession, now: Date = .now) throws -> WorkoutSummary {
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        guard session.sets.contains(where: { $0.isCompleted && $0.performedBy == .me }) else {
            throw WorkoutSessionError.nothingLogged
        }
        let startedAt = session.startedAt ?? session.date
        let summary = WorkoutSummary.make(
            exercises: summaryInputs(for: session, finishedAt: now),
            startedAt: startedAt,
            endedAt: now,
            duoSync: duoSync(in: session)
        )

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
        timer.reset()
        return summary
    }

    /// Deletes the workout and everything logged in it.
    func discard(_ session: WorkoutSession) throws {
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        try context.saveChanges { context.delete(session) }
        timer.reset()
    }

    // MARK: - Sets

    /// Logs a planned set, or corrects one already logged. A newly logged set
    /// records when it happened and the rest before it, and carries a changed
    /// weight forward to the same person's next planned rows.
    ///
    /// The user's set starts their rest timer and, in Duo mode, the
    /// partner's set at the same moment. The partner's set hands the turn
    /// back to the user, whose rest keeps counting.
    func log(_ set: LoggedSet, weightKg: Double, reps: Int, rir: Int?, now: Date = .now) throws {
        guard let sessionExercise = set.sessionExercise, let session = sessionExercise.session else {
            throw WorkoutSessionError.setNotInSession
        }
        guard !session.isFinished else { throw WorkoutSessionError.sessionFinished }
        try Self.validate(weightKg: weightKg, reps: reps, rir: rir)

        let isNew = !set.isCompleted
        let performer = set.performedBy
        let previousWeight = set.weightKg
        let setStartedAt = performer == .me ? timer.phase.setStartedAt : timer.partner?.setStartedAt

        try context.saveChanges {
            set.weightKg = weightKg
            set.achievedReps = reps
            set.rir = rir
            guard isNew else { return }

            let measurement = RestMeasurement.measure(
                completedAt: now,
                reps: reps,
                setStartedAt: setStartedAt,
                previousCompletedAt: latestCompletion(in: session, by: performer, excluding: set, before: now)
            )
            set.completedAt = now
            set.restBefore = measurement.restBefore
            set.restStatus = measurement.restBefore.map { sessionExercise.restRange.status(forRestSeconds: $0) }
            set.setDuration = measurement.setDuration
            if performer == .partner, let partner = session.partner, partner.keepsHistory {
                set.partner = partner
            }
            carryWeightForward(after: set, in: sessionExercise, from: previousWeight, to: weightKg)
        }

        guard isNew else { return }
        switch performer {
        case .me:
            timer.update(state: timer.state.afterLoggingMySet(at: now, rest: restTimer(after: set, in: session, now: now)))
        case .partner:
            timer.update(state: timer.state.afterLoggingPartnerSet())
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
            set.partner = nil
        }
        if set.performedBy == .me {
            if timer.phase.restTimer?.startedAt == completedAt {
                timer.update(.idle)
            }
            // The partner's set that this log started did not happen yet.
            if timer.partner?.setStartedAt == completedAt {
                timer.update(state: timer.state.afterLoggingPartnerSet())
            }
        }
        if let session = set.sessionExercise?.session {
            refreshRestTimer(in: session)
        }
    }

    /// Adds a planned row copying the exercise's last row; in Duo mode the
    /// partner gets a matching row copying their own last row.
    @discardableResult
    func addSet(to sessionExercise: SessionExercise) throws -> LoggedSet {
        try ensureEditable(sessionExercise.session)
        let mine = rows(of: sessionExercise, by: .me)
        guard mine.count < SetLoggingLimits.setsPerExercise.upperBound else { throw WorkoutSessionError.tooManySets }
        let partnerRows = rows(of: sessionExercise, by: .partner)
        let addsPartnerRow = sessionExercise.session?.isDuo == true
            && !partnerRows.contains { $0.setIndex == mine.count }

        let added = try context.saveChanges {
            reindex(mine)
            let set = insertRow(copying: mine.last, at: mine.count, for: .me, into: sessionExercise)
            if addsPartnerRow {
                insertRow(copying: partnerRows.last ?? set, at: mine.count, for: .partner, into: sessionExercise)
            }
            return set
        }
        if let session = sessionExercise.session {
            refreshRestTimer(in: session)
        }
        return added
    }

    /// Removes a row. Removing one of the user's rows in Duo mode also
    /// removes the partner's matching row if it is still planned. Each
    /// person's rows stay numbered 1, 2, 3…
    func removeSet(_ set: LoggedSet) throws {
        guard let sessionExercise = set.sessionExercise else { throw WorkoutSessionError.setNotInSession }
        try ensureEditable(sessionExercise.session)
        let twin = set.performedBy == .me
            ? rows(of: sessionExercise, by: .partner).first(where: { $0.setIndex == set.setIndex && !$0.isCompleted })
            : nil
        let removed = Set([set, twin].compactMap { $0?.persistentModelID })
        let remainingMine = rows(of: sessionExercise, by: .me).filter { !removed.contains($0.persistentModelID) }
        let remainingPartner = rows(of: sessionExercise, by: .partner).filter { !removed.contains($0.persistentModelID) }
        let completedAt = set.completedAt
        let wasMine = set.performedBy == .me
        let session = sessionExercise.session
        try context.saveChanges {
            context.delete(set)
            if let twin { context.delete(twin) }
            reindex(remainingMine)
            reindex(remainingPartner)
        }
        if wasMine, let completedAt, timer.phase.restTimer?.startedAt == completedAt {
            timer.update(.idle)
        }
        if let session {
            refreshRestTimer(in: session)
        }
    }

    // MARK: - Timer

    /// Ends the rest now and times the set (exact rest and set duration).
    /// In Duo mode it is the user's turn from now.
    func startSet(now: Date = .now) {
        timer.update(state: timer.state.startingMySet(at: now))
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

    /// Shows the weight and reps being entered for a planned set on the Lock
    /// Screen and in the rest alerts, before the set is logged. Only the set
    /// the running rest leads into appears there.
    func showDraft(weightKg: Double, reps: Int, for set: LoggedSet) {
        guard let session = set.sessionExercise?.session else { return }
        refreshRestTimer(in: session, draft: (set, weightKg, reps))
    }

    // MARK: - Duo mode

    /// Trains with `partner` from now on: every exercise gets the partner's
    /// rows, pre-filled from the partner's own history when they keep one,
    /// otherwise from the user's rows. Choosing another partner replaces the
    /// previous partner's planned rows; logged ones stay.
    func enableDuo(with partner: Partner, in session: WorkoutSession) throws {
        try ensureEditable(session)
        let isSamePartner = session.isDuo && session.partner?.persistentModelID == partner.persistentModelID
        let replaced = isSamePartner ? [] : pendingPartnerRows(in: session)
        let replacedIDs = Set(replaced.map(\.persistentModelID))
        try context.saveChanges {
            replaced.forEach { context.delete($0) }
            session.isDuo = true
            session.partner = partner
            for sessionExercise in session.orderedExercises {
                insertPartnerRows(into: sessionExercise, partner: partner, ignoring: replacedIDs)
            }
        }
        if !isSamePartner {
            timer.update(state: WorkoutTimerState(phase: timer.phase, partner: PartnerClock(name: partner.name)))
        }
    }

    /// Back to training alone: the partner's planned rows are deleted, their
    /// logged sets stay with the workout.
    func disableDuo(in session: WorkoutSession) throws {
        try ensureEditable(session)
        guard session.isDuo else { return }
        let pending = pendingPartnerRows(in: session)
        let keepsPartner = session.sets.contains { $0.performedBy == .partner && $0.isCompleted }
        try context.saveChanges {
            pending.forEach { context.delete($0) }
            session.isDuo = false
            if !keepsPartner {
                session.partner = nil
            }
        }
        timer.update(state: timer.state.with(partnerNamed: nil))
    }

    /// The big swap button: hands the turn over without logging. Handing it
    /// to the partner times their set from now.
    func swapTurn(now: Date = .now) {
        timer.update(state: timer.state.swappingTurn(at: now))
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
            if session.isDuo, let partner = session.partner {
                insertPartnerRows(into: sessionExercise, partner: partner)
            }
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
            if let session = sessionExercise.session, session.isDuo, let partner = session.partner {
                refillPartnerRows(of: sessionExercise, with: exercise, partner: partner)
            }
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

    /// The limits for a logged set, also for corrections in the history.
    static func validate(weightKg: Double, reps: Int, rir: Int?) throws {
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
        let rows = plannedRows(count: count, for: sessionExercise, exercise: exercise)
        for (index, row) in rows.enumerated() {
            let set = LoggedSet(setIndex: index, weightKg: row.weightKg, targetReps: row.targetReps)
            context.insert(set)
            set.sessionExercise = sessionExercise
            set.exercise = exercise
        }
    }

    private func refillPlannedSets(of sessionExercise: SessionExercise, with exercise: Exercise) {
        let pending = rows(of: sessionExercise, by: .me).filter { !$0.isCompleted }
        let rows = plannedRows(count: pending.count, for: sessionExercise, exercise: exercise)
        for (set, row) in zip(pending, rows) {
            set.weightKg = row.weightKg
            set.targetReps = row.targetReps
            set.exercise = exercise
        }
    }

    /// The user's planned rows: the progression suggestion, or the last
    /// performance repeated when the engine has none (no usable history).
    private func plannedRows(count: Int, for sessionExercise: SessionExercise, exercise: Exercise) -> [PrefilledSet] {
        if let suggestion = progression.suggestion(for: exercise, plan: sessionExercise, plannedSets: count) {
            return suggestion.rows
        }
        let history = sessions.lastPerformance(of: exercise)?.sets ?? []
        return SetPrefill.rows(count: count, repRange: sessionExercise.repRange, lastPerformance: history)
    }

    /// Partner rows for each of the user's rows that has none yet.
    ///
    /// - Parameter ignoring: Partner rows deleted in the same save, which
    ///   the relationship may still list.
    private func insertPartnerRows(
        into sessionExercise: SessionExercise,
        partner: Partner,
        ignoring deleted: Set<PersistentIdentifier> = []
    ) {
        let mine = rows(of: sessionExercise, by: .me)
        let taken = Set(rows(of: sessionExercise, by: .partner)
            .filter { !deleted.contains($0.persistentModelID) }
            .map(\.setIndex))
        let prefill = partnerPrefill(for: sessionExercise, exercise: sessionExercise.exercise, partner: partner, count: mine.count)
        for row in mine where !taken.contains(row.setIndex) {
            let planned = prefill?[safe: row.setIndex]
            let set = LoggedSet(
                setIndex: row.setIndex,
                weightKg: planned?.weightKg ?? row.weightKg,
                targetReps: planned?.targetReps ?? row.targetReps,
                performedBy: .partner
            )
            context.insert(set)
            set.sessionExercise = sessionExercise
            set.exercise = row.exercise ?? sessionExercise.exercise
        }
    }

    /// After a swap, the partner's planned rows follow the new exercise.
    private func refillPartnerRows(of sessionExercise: SessionExercise, with exercise: Exercise, partner: Partner) {
        let mine = rows(of: sessionExercise, by: .me)
        let prefill = partnerPrefill(for: sessionExercise, exercise: exercise, partner: partner, count: mine.count)
        for set in rows(of: sessionExercise, by: .partner) where !set.isCompleted {
            let fallback = mine.first { $0.setIndex == set.setIndex }
            if let planned = prefill?[safe: set.setIndex] {
                set.weightKg = planned.weightKg
                set.targetReps = planned.targetReps
            } else if let fallback {
                set.weightKg = fallback.weightKg
                set.targetReps = fallback.targetReps
            }
            set.exercise = exercise
        }
    }

    /// The partner's rows from their own last performance; `nil` when they
    /// keep no history or have none for this exercise.
    private func partnerPrefill(
        for sessionExercise: SessionExercise,
        exercise: Exercise?,
        partner: Partner,
        count: Int
    ) -> [PrefilledSet]? {
        guard partner.keepsHistory, let exercise, let last = sessions.lastPerformance(of: exercise, by: partner) else {
            return nil
        }
        return SetPrefill.rows(count: count, repRange: sessionExercise.repRange, lastPerformance: last.sets)
    }

    private func pendingPartnerRows(in session: WorkoutSession) -> [LoggedSet] {
        session.sets.filter { $0.performedBy == .partner && !$0.isCompleted }
    }

    /// Keeps the timer's partner in step with the workout, e.g. after the
    /// saved timer was lost.
    private func syncDuoClock(with session: WorkoutSession) {
        let name = session.isDuo ? session.partner?.name : nil
        guard timer.partner?.name != name else { return }
        timer.update(state: timer.state.with(partnerNamed: name))
    }

    /// A planned row copying `template`'s values (achieved reps if logged).
    @discardableResult
    private func insertRow(
        copying template: LoggedSet?,
        at index: Int,
        for performer: Performer,
        into sessionExercise: SessionExercise
    ) -> LoggedSet {
        let set = LoggedSet(
            setIndex: index,
            weightKg: template?.weightKg ?? 0,
            targetReps: template?.achievedReps ?? template?.targetReps ?? sessionExercise.repMin,
            performedBy: performer
        )
        context.insert(set)
        set.sessionExercise = sessionExercise
        set.exercise = sessionExercise.exercise
        return set
    }

    private func rows(of sessionExercise: SessionExercise, by performer: Performer) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == performer }
    }

    /// When someone changes the weight while logging, their later planned
    /// rows that still had the old weight follow along.
    private func carryWeightForward(after set: LoggedSet, in sessionExercise: SessionExercise, from oldWeight: Double, to newWeight: Double) {
        guard abs(oldWeight - newWeight) > 0.000_1 else { return }
        for later in rows(of: sessionExercise, by: set.performedBy)
        where !later.isCompleted && later.setIndex > set.setIndex && abs(later.weightKg - oldWeight) < 0.000_1 {
            later.weightKg = newWeight
        }
    }

    private func latestCompletion(in session: WorkoutSession, by performer: Performer, excluding set: LoggedSet, before date: Date) -> Date? {
        session.sets
            .filter { $0.performedBy == performer && $0.persistentModelID != set.persistentModelID }
            .compactMap(\.completedAt)
            .filter { $0 <= date }
            .max()
    }

    /// The rest toward the next planned set; `nil` after the last set.
    private func restTimer(after set: LoggedSet, in session: WorkoutSession, now: Date) -> RestTimer? {
        guard let next = nextPlannedSet(after: set, in: session), let nextExercise = next.sessionExercise else {
            return nil
        }
        return RestTimer(
            startedAt: now,
            range: nextExercise.restRange,
            exerciseName: nextExercise.exercise?.name ?? "Next set",
            nextSet: plan(for: next, in: nextExercise)
        )
    }

    /// Keeps a running rest pointed at the right next set after the
    /// workout's sets or exercises change (shown on the Lock Screen). The
    /// countdown itself is left alone.
    private func refreshRestTimer(
        in session: WorkoutSession,
        draft: (set: LoggedSet, weightKg: Double, reps: Int)? = nil
    ) {
        guard var rest = timer.phase.restTimer else { return }
        let restingAfter = session.sets.first { $0.performedBy == .me && $0.completedAt == rest.startedAt }
        if let next = nextPlannedSet(after: restingAfter, in: session), let nextExercise = next.sessionExercise {
            var nextSet = plan(for: next, in: nextExercise)
            if let draft, draft.set.persistentModelID == next.persistentModelID {
                nextSet.weightKg = draft.weightKg
                nextSet.reps = draft.reps
            }
            rest.exerciseName = nextExercise.exercise?.name ?? rest.exerciseName
            rest.nextSet = nextSet
        } else {
            rest.nextSet = nil
        }
        timer.update(.resting(rest))
    }

    /// The next row of the same exercise as `logged`, else the first planned
    /// row of the workout.
    private func nextPlannedSet(after logged: LoggedSet?, in session: WorkoutSession) -> LoggedSet? {
        let pending = session.orderedExercises.flatMap { sessionExercise in
            rows(of: sessionExercise, by: .me).filter { !$0.isCompleted }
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
        let mine = rows(of: sessionExercise, by: .me)
        let index = mine.firstIndex { $0.persistentModelID == set.persistentModelID } ?? set.setIndex
        return SetPlan(number: index + 1, count: mine.count, weightKg: set.weightKg, reps: set.targetReps)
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

    /// One exercise's completed sets in the workout being finished.
    private struct SummaryGroup {
        let exercise: Exercise?
        let name: String
        /// The workout slot it was first done in: ranges and increment.
        let plan: SessionExercise
        /// The user's rows in that slot, logged or not.
        let plannedSets: Int
        var sets: [LoggedSet]

        /// Sets are grouped by exercise; a set whose exercise was deleted
        /// falls back to its name.
        enum Key: Hashable {
            case exercise(PersistentIdentifier)
            case name(String)
        }
    }

    /// The user's working sets only: partner sets never count. One entry
    /// per exercise in workout order, with its earlier sets (for records)
    /// and the suggestion for next time.
    private func summaryInputs(for session: WorkoutSession, finishedAt: Date) -> [WorkoutSummary.ExerciseInput] {
        var groups: [SummaryGroup] = []
        var groupIndex: [SummaryGroup.Key: Int] = [:]
        for sessionExercise in session.orderedExercises {
            let mine = rows(of: sessionExercise, by: .me)
            for set in mine where set.isCompleted && !set.isWarmup {
                let exercise = set.exercise ?? sessionExercise.exercise
                let name = exercise?.name ?? "Exercise"
                let key = exercise.map { SummaryGroup.Key.exercise($0.persistentModelID) } ?? .name(name)
                if let index = groupIndex[key] {
                    groups[index].sets.append(set)
                } else {
                    groupIndex[key] = groups.count
                    groups.append(SummaryGroup(exercise: exercise, name: name, plan: sessionExercise, plannedSets: mine.count, sets: [set]))
                }
            }
        }
        return groups.map { group in
            let performed = group.sets.map(WorkoutSessionRepository.performedSet)
            let statuses = group.sets.compactMap(\.restStatus)
            guard let exercise = group.exercise else {
                return WorkoutSummary.ExerciseInput(name: group.name, sets: performed, restStatuses: statuses)
            }
            return WorkoutSummary.ExerciseInput(
                name: group.name,
                sets: performed,
                restStatuses: statuses,
                history: progression.recordHistory(of: exercise),
                next: progression.nextSuggestion(
                    for: exercise,
                    plan: group.plan,
                    plannedSets: group.plannedSets,
                    current: group.sets,
                    finishedAt: finishedAt
                )
            )
        }
    }

    /// How the partner's sets lined up with the user's rests: each partner
    /// row follows the user's row with the same index. `nil` when the
    /// partner logged nothing.
    private func duoSync(in session: WorkoutSession) -> DuoSyncTally? {
        var turns: [DuoSyncTally.Turn] = []
        for sessionExercise in session.orderedExercises {
            let myEnds = Dictionary(
                rows(of: sessionExercise, by: .me).compactMap { set in set.completedAt.map { (set.setIndex, $0) } },
                uniquingKeysWith: { first, _ in first }
            )
            for partnerSet in rows(of: sessionExercise, by: .partner) {
                guard let finished = partnerSet.completedAt, let myEnd = myEnds[partnerSet.setIndex] else { continue }
                turns.append(DuoSyncTally.Turn(myRestStartedAt: myEnd, partnerFinishedAt: finished, range: sessionExercise.restRange))
            }
        }
        let partnerLogged = session.sets.contains { $0.performedBy == .partner && $0.isCompleted }
        return partnerLogged ? DuoSyncTally.make(turns) : nil
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
