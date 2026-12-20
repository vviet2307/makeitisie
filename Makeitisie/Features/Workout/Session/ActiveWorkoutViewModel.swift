import Foundation
import MakeitisieCore
import Observation
import SwiftData

/// Values being edited for the focused set row. Applied to the set only when
/// the user taps Log (or Save), so stepping never writes half-finished values.
struct SetDraft: Equatable {
    let setID: PersistentIdentifier
    var weightKg: Double
    var reps: Int
    var rir: Int?
}

/// What the summary sheet shows after finishing.
struct CompletedWorkout: Identifiable {
    let id = UUID()
    let dayName: String
    let summary: WorkoutSummary
    let nextDayName: String?
}

/// Drives the active workout screen. One set row is focused at a time; it
/// shows the big steppers and the Log button. Logging moves focus to the
/// next planned set.
@MainActor
@Observable
final class ActiveWorkoutViewModel {
    enum LoadState: Equatable {
        case loading
        case active
        case noSession
        case failed(String)
    }

    private(set) var loadState: LoadState = .loading
    private(set) var session: WorkoutSession?
    private(set) var weightUnit: WeightUnit = .kg
    private(set) var weightStepper = WeightStepper(unit: .kg, step: 2.5)
    private(set) var draft: SetDraft?
    /// Incremented on every logged set; drives the success haptic.
    private(set) var loggedCount = 0
    var completedWorkout: CompletedWorkout?
    var errorAlert = ErrorAlert()

    private var lastPerformances: [PersistentIdentifier: LastPerformance] = [:]
    private let workouts: WorkoutSessionService
    private let settings: SettingsRepository

    init(services: AppServices) {
        self.workouts = services.workouts
        self.settings = services.settings
    }

    // MARK: - Loading

    func load() {
        do {
            let preferences = try settings.current()
            weightUnit = preferences.weightUnit
            weightStepper = WeightStepper(unit: preferences.weightUnit, stepKilograms: preferences.weightStepKg)
            session = try workouts.activeSession()
            loadState = session == nil ? .noSession : .active
            refreshLastPerformances()
            if draft == nil || focusedSet == nil {
                focusFirstPendingSet()
            }
        } catch {
            loadState = .failed(error.localizedDescription)
        }
    }

    var title: String {
        guard let name = session?.programDayName, !name.isEmpty else { return "Workout" }
        return name
    }

    var exercises: [SessionExercise] {
        session?.orderedExercises ?? []
    }

    var hasProgramDay: Bool {
        session?.programDay != nil
    }

    var completedSetCount: Int {
        mySets.filter(\.isCompleted).count
    }

    var totalSetCount: Int {
        mySets.count
    }

    var pendingSetCount: Int {
        totalSetCount - completedSetCount
    }

    var timerPhase: WorkoutTimerPhase {
        workouts.timer.phase
    }

    // MARK: - Display helpers

    func rows(of sessionExercise: SessionExercise) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == .me }
    }

    func isFocused(_ set: LoggedSet) -> Bool {
        draft?.setID == set.persistentModelID
    }

    func weightText(_ kilograms: Double, for exercise: Exercise?) -> String {
        if kilograms == 0, exercise?.equipment == .bodyweight {
            return "Bodyweight"
        }
        return WeightFormatter.string(fromKilograms: kilograms, unit: weightUnit)
    }

    /// "Last · 3 Mar: 60 kg × 10, 10, 9"
    func lastPerformanceText(for sessionExercise: SessionExercise) -> String? {
        guard let exercise = sessionExercise.exercise,
              let last = lastPerformances[exercise.persistentModelID] else { return nil }
        let date = last.date.formatted(.dateTime.day().month(.abbreviated))
        return "Last · \(date): \(PerformedSetFormatter.summary(of: last.sets, unit: weightUnit))"
    }

    // MARK: - Focus and draft

    func focus(_ set: LoggedSet) {
        draft = SetDraft(
            setID: set.persistentModelID,
            weightKg: set.weightKg,
            reps: set.achievedReps ?? set.targetReps,
            rir: set.rir
        )
    }

    var focusedSet: LoggedSet? {
        guard let draft else { return nil }
        return mySets.first { $0.persistentModelID == draft.setID }
    }

    func incrementWeight() {
        guard let weight = draft?.weightKg else { return }
        draft?.weightKg = weightStepper.increment(kilograms: weight)
    }

    func decrementWeight() {
        guard let weight = draft?.weightKg else { return }
        draft?.weightKg = weightStepper.decrement(kilograms: weight)
    }

    func incrementReps() {
        guard let reps = draft?.reps, reps < SetLoggingLimits.reps.upperBound else { return }
        draft?.reps = reps + 1
    }

    func decrementReps() {
        guard let reps = draft?.reps, reps > SetLoggingLimits.reps.lowerBound else { return }
        draft?.reps = reps - 1
    }

    var rir: Int? {
        get { draft?.rir }
        set { draft?.rir = newValue }
    }

    // MARK: - Sets

    func logFocusedSet() {
        guard let draft, let set = focusedSet else { return }
        let wasCompleted = set.isCompleted
        do {
            try workouts.log(set, weightKg: draft.weightKg, reps: draft.reps, rir: draft.rir)
            loggedCount += 1
            if wasCompleted {
                focus(set)
            } else {
                focusNextPendingSet(after: set)
            }
        } catch {
            errorAlert.show(error)
        }
    }

    func undoFocusedSet() {
        guard let set = focusedSet else { return }
        perform {
            try workouts.unlog(set)
            focus(set)
        }
    }

    func addSet(to sessionExercise: SessionExercise) {
        perform {
            let set = try workouts.addSet(to: sessionExercise)
            focus(set)
        }
    }

    func removeFocusedSet() {
        guard let set = focusedSet else { return }
        let sessionExercise = set.sessionExercise
        perform {
            try workouts.removeSet(set)
            draft = nil
            if let sessionExercise, let next = rows(of: sessionExercise).first(where: { !$0.isCompleted }) {
                focus(next)
            } else {
                focusFirstPendingSet()
            }
        }
    }

    // MARK: - Exercises

    func addExercise(_ exercise: Exercise, alsoAddToProgram: Bool) {
        guard let session else { return }
        perform {
            let added = try workouts.addExercise(exercise, to: session, alsoAddToProgram: alsoAddToProgram)
            refreshLastPerformances()
            if let first = rows(of: added).first {
                focus(first)
            }
        }
    }

    func swap(_ sessionExercise: SessionExercise, with exercise: Exercise, alsoUpdateProgram: Bool) {
        perform {
            try workouts.swapExercise(sessionExercise, with: exercise, alsoUpdateProgram: alsoUpdateProgram)
            refreshLastPerformances()
            if let focusedSet { focus(focusedSet) }
        }
    }

    func remove(_ sessionExercise: SessionExercise, alsoRemoveFromProgram: Bool) {
        let containsFocus = rows(of: sessionExercise).contains { isFocused($0) }
        perform {
            try workouts.removeExercise(sessionExercise, alsoRemoveFromProgram: alsoRemoveFromProgram)
            if containsFocus {
                draft = nil
                focusFirstPendingSet()
            }
        }
    }

    func setExerciseOrder(_ ordered: [SessionExercise], alsoUpdateProgram: Bool) {
        guard let session else { return }
        perform {
            try workouts.setExerciseOrder(ordered, in: session, alsoUpdateProgram: alsoUpdateProgram)
        }
    }

    // MARK: - Timer

    func startSet() {
        workouts.startSet()
    }

    func extendRest() {
        workouts.extendRest()
    }

    func shortenRest() {
        workouts.shortenRest()
    }

    func dismissTimer() {
        workouts.dismissTimer()
    }

    // MARK: - Finish

    func finish() {
        guard let session else { return }
        do {
            let dayName = session.programDayName
            let summary = try workouts.finish(session)
            let nextDayName = session.programDay?.program?.nextDay?.name
            // Drop references to rows the finish removed before the view redraws.
            draft = nil
            self.session = nil
            completedWorkout = CompletedWorkout(dayName: dayName, summary: summary, nextDayName: nextDayName)
        } catch {
            errorAlert.show(error)
        }
    }

    /// - Returns: `true` when the workout was deleted.
    func discard() -> Bool {
        guard let session else { return true }
        do {
            draft = nil
            self.session = nil
            try workouts.discard(session)
            return true
        } catch {
            self.session = session
            errorAlert.show(error)
            return false
        }
    }

    // MARK: - Private

    private var mySets: [LoggedSet] {
        exercises.flatMap { rows(of: $0) }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorAlert.show(error)
        }
    }

    private func refreshLastPerformances() {
        var performances: [PersistentIdentifier: LastPerformance] = [:]
        for exercise in exercises.compactMap(\.exercise) {
            if let last = workouts.lastPerformance(of: exercise) {
                performances[exercise.persistentModelID] = last
            }
        }
        lastPerformances = performances
    }

    private func focusFirstPendingSet() {
        if let pending = mySets.first(where: { !$0.isCompleted }) {
            focus(pending)
        } else {
            draft = nil
        }
    }

    /// Next row of the same exercise, else the first planned row anywhere.
    private func focusNextPendingSet(after set: LoggedSet) {
        let sameExercise = set.sessionExercise.flatMap { sessionExercise in
            rows(of: sessionExercise).first { !$0.isCompleted && $0.setIndex > set.setIndex }
        }
        if let next = sameExercise ?? mySets.first(where: { !$0.isCompleted }) {
            focus(next)
        } else {
            draft = nil
        }
    }
}
