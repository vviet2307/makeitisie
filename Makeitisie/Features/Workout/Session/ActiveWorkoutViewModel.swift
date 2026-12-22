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
    /// The Duo partner when they logged sets; `nil` when training alone.
    let partnerName: String?
    let restSuggestions: RestSuggestionsModel
}

/// "Short rest, expect fewer reps", shown for a moment after "Start set".
struct ShortRestNotice: Identifiable, Equatable {
    let id = UUID()
}

/// Drives the active workout screen. One set row is focused at a time; it
/// shows the big steppers and the Log button. Logging moves focus to the
/// next planned set.
///
/// In Duo mode the partner's rows sit next to the user's and focus follows
/// the turn: logging the user's set focuses the partner's matching row, and
/// logging the partner's set focuses the user's next one.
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
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    private(set) var shortRestNotice: ShortRestNotice?
    var completedWorkout: CompletedWorkout?
    var errorAlert = ErrorAlert()

    private var lastPerformances: [PersistentIdentifier: LastPerformance] = [:]
    /// Pre-workout suggestions by workout slot (`SessionExercise`), from
    /// finished workouts only.
    private var suggestions: [PersistentIdentifier: ProgressionSuggestion] = [:]
    private let workouts: WorkoutSessionService
    private let settings: SettingsRepository
    private let restSuggestions: RestSuggestionService
    private let progression: ProgressionService

    init(services: AppServices) {
        self.workouts = services.workouts
        self.settings = services.settings
        self.restSuggestions = services.restSuggestions
        self.progression = services.progression
    }

    // MARK: - Loading

    func load() {
        do {
            let preferences = try settings.current()
            weightUnit = preferences.weightUnit
            weightStepper = WeightStepper(unit: preferences.weightUnit, stepKilograms: preferences.weightStepKg)
            session = try workouts.activeSession()
            loadState = session == nil ? .noSession : .active
            refreshHistory()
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

    // MARK: - Duo mode

    var isDuo: Bool {
        session?.isDuo == true
    }

    /// The partner's name while Duo mode is on.
    var partnerName: String? {
        isDuo ? session?.partner?.name : nil
    }

    var currentPartnerID: PersistentIdentifier? {
        isDuo ? session?.partner?.persistentModelID : nil
    }

    var partnerClock: PartnerClock? {
        workouts.timer.partner
    }

    var turn: Performer {
        workouts.timer.state.turn
    }

    func startDuo(with partner: Partner) {
        guard let session else { return }
        perform {
            try workouts.enableDuo(with: partner, in: session)
            focusCurrentTurn()
        }
    }

    func stopDuo() {
        guard let session else { return }
        perform {
            try workouts.disableDuo(in: session)
            if focusedSet == nil {
                draft = nil
                focusFirstPendingSet()
            }
        }
    }

    /// The big swap button. Focus follows the turn.
    func swapTurn() {
        workouts.swapTurn()
        focusCurrentTurn()
    }

    // MARK: - Display helpers

    /// Rows shown on an exercise card: the user's, and in Duo mode the
    /// partner's next to them.
    func rows(of sessionExercise: SessionExercise) -> [LoggedSet] {
        isDuo ? sessionExercise.orderedSets : myRows(of: sessionExercise)
    }

    func myRows(of sessionExercise: SessionExercise) -> [LoggedSet] {
        sessionExercise.orderedSets.filter { $0.performedBy == .me }
    }

    func isFocused(_ set: LoggedSet) -> Bool {
        draft?.setID == set.persistentModelID
    }

    /// "Alex" for partner rows, `nil` for the user's.
    func performerName(of set: LoggedSet) -> String? {
        set.performedBy == .partner ? (session?.partner?.name ?? "Partner") : nil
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

    /// The card's progression tag: "Rest longer next set" right after a
    /// short-rest miss in this workout, else the suggestion the workout
    /// started with.
    func progressionHint(for sessionExercise: SessionExercise) -> ProgressionHint? {
        let completed = myRows(of: sessionExercise).filter(\.isCompleted)
        if let live = progression.liveHint(after: completed) {
            return live
        }
        return suggestions[sessionExercise.persistentModelID]?.hint(unit: weightUnit)
    }

    // MARK: - Focus and draft

    func focus(_ set: LoggedSet) {
        draft = SetDraft(
            setID: set.persistentModelID,
            weightKg: set.weightKg,
            reps: set.achievedReps ?? set.targetReps,
            rir: set.rir
        )
        showDraftInRest()
    }

    var focusedSet: LoggedSet? {
        guard let draft else { return nil }
        return visibleSets.first { $0.persistentModelID == draft.setID }
    }

    func incrementWeight() {
        guard let weight = draft?.weightKg else { return }
        draft?.weightKg = weightStepper.increment(kilograms: weight)
        showDraftInRest()
    }

    func decrementWeight() {
        guard let weight = draft?.weightKg else { return }
        draft?.weightKg = weightStepper.decrement(kilograms: weight)
        showDraftInRest()
    }

    /// A typed weight.
    func setWeight(_ kilograms: Double) {
        draft?.weightKg = kilograms
        showDraftInRest()
    }

    func incrementReps() {
        guard let reps = draft?.reps, reps < SetLoggingLimits.reps.upperBound else { return }
        draft?.reps = reps + 1
        showDraftInRest()
    }

    func decrementReps() {
        guard let reps = draft?.reps, reps > SetLoggingLimits.reps.lowerBound else { return }
        draft?.reps = reps - 1
        showDraftInRest()
    }

    /// Keeps the Lock Screen and the rest alerts on the numbers in the card.
    private func showDraftInRest() {
        guard let draft, let set = focusedSet else { return }
        workouts.showDraft(weightKg: draft.weightKg, reps: draft.reps, for: set)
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
                focusAfterLogging(set)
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
            deletedCount += 1
            draft = nil
            if let sessionExercise, let next = myRows(of: sessionExercise).first(where: { !$0.isCompleted }) {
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
            refreshHistory()
            if let first = myRows(of: added).first {
                focus(first)
            }
        }
    }

    func swap(_ sessionExercise: SessionExercise, with exercise: Exercise, alsoUpdateProgram: Bool) {
        perform {
            try workouts.swapExercise(sessionExercise, with: exercise, alsoUpdateProgram: alsoUpdateProgram)
            refreshHistory()
            if let focusedSet { focus(focusedSet) }
        }
    }

    func remove(_ sessionExercise: SessionExercise, alsoRemoveFromProgram: Bool) {
        let containsFocus = rows(of: sessionExercise).contains { isFocused($0) }
        perform {
            try workouts.removeExercise(sessionExercise, alsoRemoveFromProgram: alsoRemoveFromProgram)
            deletedCount += 1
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

    /// Starts the user's set. Before the range minimum on a compound lift it
    /// also warns "Short rest, expect fewer reps", without stopping anything.
    func startSet(now: Date = .now) {
        if let rest = timerPhase.restTimer, rest.warnsOfShortRest(at: now, isCompound: upcomingSetIsCompound) {
            shortRestNotice = ShortRestNotice()
        }
        workouts.startSet(now: now)
        if isDuo, focusedSet?.performedBy != .me, let mine = upcomingMySet {
            focus(mine)
        }
    }

    func clearShortRestNotice(_ notice: ShortRestNotice) {
        if shortRestNotice == notice {
            shortRestNotice = nil
        }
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

    /// When the last set was logged, once it's long enough ago that the
    /// workout was probably left running.
    var forgottenEnd: Date? {
        session.flatMap { workouts.forgottenEnd(of: $0) }
    }

    /// - Parameter end: When the workout ended; now unless it was left running.
    func finish(at end: Date = .now) {
        guard let session else { return }
        do {
            let dayName = session.programDayName
            let summary = try workouts.finish(session, now: end)
            let nextDayName = session.programDay?.program?.nextDay?.name
            let partnerName = summary.duoSync == nil ? nil : session.partner?.name
            let suggestions = RestSuggestionsModel(
                pending: restSuggestions.suggestions(after: session),
                service: restSuggestions
            )
            // Drop references to rows the finish removed before the view redraws.
            draft = nil
            self.session = nil
            completedWorkout = CompletedWorkout(
                dayName: dayName,
                summary: summary,
                nextDayName: nextDayName,
                partnerName: partnerName,
                restSuggestions: suggestions
            )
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
        exercises.flatMap { myRows(of: $0) }
    }

    private var visibleSets: [LoggedSet] {
        exercises.flatMap { rows(of: $0) }
    }

    /// The user's set about to start: the focused row if it is theirs and
    /// planned, else their first planned row.
    private var upcomingMySet: LoggedSet? {
        if let focusedSet, focusedSet.performedBy == .me, !focusedSet.isCompleted {
            return focusedSet
        }
        return mySets.first { !$0.isCompleted }
    }

    private var upcomingSetIsCompound: Bool {
        guard let set = upcomingMySet else { return false }
        let exercise = set.exercise ?? set.sessionExercise?.exercise
        return exercise?.category.isCompound ?? false
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Reads each exercise's last performance and progression suggestion
    /// once, instead of on every redraw.
    private func refreshHistory() {
        var performances: [PersistentIdentifier: LastPerformance] = [:]
        var suggestions: [PersistentIdentifier: ProgressionSuggestion] = [:]
        for sessionExercise in exercises {
            guard let exercise = sessionExercise.exercise else { continue }
            if let last = workouts.lastPerformance(of: exercise) {
                performances[exercise.persistentModelID] = last
            }
            let planned = myRows(of: sessionExercise).count
            if let suggestion = progression.suggestion(for: exercise, plan: sessionExercise, plannedSets: planned) {
                suggestions[sessionExercise.persistentModelID] = suggestion
            }
        }
        lastPerformances = performances
        self.suggestions = suggestions
    }

    private func focusFirstPendingSet() {
        if let pending = mySets.first(where: { !$0.isCompleted }) {
            focus(pending)
        } else {
            draft = nil
        }
    }

    /// After a new log, focus moves to whoever lifts next: in Duo mode the
    /// partner after the user, the user after the partner.
    private func focusAfterLogging(_ set: LoggedSet) {
        switch set.performedBy {
        case .me:
            if isDuo, let partnerRow = pendingPartnerRow(pairedWith: set) {
                focus(partnerRow)
            } else {
                focusNextPendingSet(after: set)
            }
        case .partner:
            focusOrClear(nextPendingMyRow(near: set))
        }
    }

    /// Focus for whoever's turn it now is.
    private func focusCurrentTurn() {
        switch turn {
        case .partner:
            let paired = focusedSet.flatMap { pendingPartnerRow(pairedWith: $0) }
            if let row = paired ?? visibleSets.first(where: { $0.performedBy == .partner && !$0.isCompleted }) {
                focus(row)
            }
        case .me:
            if let row = focusedSet.flatMap({ nextPendingMyRow(near: $0) }) ?? mySets.first(where: { !$0.isCompleted }) {
                focus(row)
            }
        }
    }

    /// The partner's planned row matching `set`, else their first planned
    /// row of the same exercise.
    private func pendingPartnerRow(pairedWith set: LoggedSet) -> LoggedSet? {
        guard let sessionExercise = set.sessionExercise else { return nil }
        let pending = sessionExercise.orderedSets.filter { $0.performedBy == .partner && !$0.isCompleted }
        return pending.first { $0.setIndex == set.setIndex } ?? pending.first
    }

    /// The user's first planned row in `set`'s exercise, else anywhere.
    private func nextPendingMyRow(near set: LoggedSet) -> LoggedSet? {
        let sameExercise = set.sessionExercise.flatMap { sessionExercise in
            myRows(of: sessionExercise).first { !$0.isCompleted }
        }
        return sameExercise ?? mySets.first { !$0.isCompleted }
    }

    /// Next row of the same exercise, else the first planned row anywhere.
    private func focusNextPendingSet(after set: LoggedSet) {
        let sameExercise = set.sessionExercise.flatMap { sessionExercise in
            myRows(of: sessionExercise).first { !$0.isCompleted && $0.setIndex > set.setIndex }
        }
        focusOrClear(sameExercise ?? mySets.first { !$0.isCompleted })
    }

    private func focusOrClear(_ set: LoggedSet?) {
        if let set {
            focus(set)
        } else {
            draft = nil
        }
    }
}
