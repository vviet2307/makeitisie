import Foundation
import MakeitisieCore
import SwiftData

enum ProgramEditingError: LocalizedError, Equatable {
    case invalidName(String)
    case invalidValue(String)
    case lastDay
    case lastExercise
    case tooManyDays
    case tooManyExercises

    var errorDescription: String? {
        switch self {
        case let .invalidName(message), let .invalidValue(message):
            message
        case .lastDay:
            "A program needs at least one day."
        case .lastExercise:
            "A program needs at least one exercise."
        case .tooManyDays:
            "A program can have at most \(ProgramDocumentValidator.Limits.dayCount.upperBound) days."
        case .tooManyExercises:
            "A day can have at most \(ProgramDocumentValidator.Limits.exercisesPerDay.upperBound) exercises."
        }
    }
}

/// Edits stored programs in place. Every public method validates against the
/// same limits as program import and saves (or rolls back) as one unit, so an
/// edited program can always be exported and re-imported.
///
/// The `insert…`, `delete…`, `apply…` building blocks do not save; the
/// workout session service uses them to change a workout and its program in a
/// single save.
@MainActor
final class ProgramEditingService {
    private typealias Limits = ProgramDocumentValidator.Limits

    private let context: ModelContext
    private let settings: SettingsRepository

    init(context: ModelContext, settings: SettingsRepository) {
        self.context = context
        self.settings = settings
    }

    // MARK: - Program

    func rename(_ program: Program, to name: String) throws {
        let name = try validatedName(name, label: "Program name")
        try context.saveChanges { program.name = name }
    }

    func setNotes(_ notes: String, for program: Program) throws {
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= Limits.notesMaxLength else {
            throw ProgramEditingError.invalidValue("Notes can be at most \(Limits.notesMaxLength) characters.")
        }
        try context.saveChanges { program.notes = trimmed.isEmpty ? nil : trimmed }
    }

    // MARK: - Days

    @discardableResult
    func addDay(named name: String, to program: Program) throws -> ProgramDay {
        let name = try validatedName(name, label: "Day name")
        let days = program.orderedDays
        guard days.count < Limits.dayCount.upperBound else { throw ProgramEditingError.tooManyDays }
        return try context.saveChanges {
            let day = ProgramDay(name: name, order: days.count, muscleGroups: [])
            context.insert(day)
            day.program = program
            days.renumber()
            return day
        }
    }

    func rename(_ day: ProgramDay, to name: String) throws {
        let name = try validatedName(name, label: "Day name")
        try context.saveChanges { day.name = name }
    }

    /// Deletes a day and its planned exercises. Past workouts keep their own
    /// copy of the plan. The rotation keeps pointing at the same next day, or
    /// at the day after the deleted one.
    func deleteDay(_ day: ProgramDay) throws {
        guard let program = day.program else {
            try context.saveChanges { context.delete(day) }
            return
        }
        let days = program.orderedDays
        guard days.count > 1 else { throw ProgramEditingError.lastDay }
        guard program.exerciseCount - day.exercises.count > 0 else { throw ProgramEditingError.lastExercise }

        let deletedIndex = days.firstIndex { $0.persistentModelID == day.persistentModelID }
        let nextDayID = program.nextDay?.persistentModelID
        let remaining = days.filter { $0.persistentModelID != day.persistentModelID }

        try context.saveChanges {
            context.delete(day)
            remaining.renumber()
            if let nextIndex = remaining.firstIndex(where: { $0.persistentModelID == nextDayID }) {
                program.nextDayIndex = nextIndex
            } else {
                program.nextDayIndex = (deletedIndex ?? 0) % remaining.count
            }
        }
    }

    /// Reorders days; the rotation keeps pointing at the same next day.
    func moveDays(in program: Program, fromOffsets source: IndexSet, toOffset destination: Int) throws {
        let nextDayID = program.nextDay?.persistentModelID
        let reordered = program.orderedDays.moving(fromOffsets: source, toOffset: destination)
        try context.saveChanges {
            reordered.renumber()
            if let nextIndex = reordered.firstIndex(where: { $0.persistentModelID == nextDayID }) {
                program.nextDayIndex = nextIndex
            }
        }
    }

    /// Makes `day` the next one to train.
    func setNextDay(_ day: ProgramDay) throws {
        guard let program = day.program,
              let index = program.orderedDays.firstIndex(where: { $0.persistentModelID == day.persistentModelID })
        else { return }
        try context.saveChanges { program.nextDayIndex = index }
    }

    // MARK: - Exercises

    @discardableResult
    func addExercise(_ exercise: Exercise, to day: ProgramDay) throws -> PlannedExercise {
        try context.saveChanges { try insertPlannedExercise(exercise, into: day) }
    }

    func removeExercise(_ planned: PlannedExercise) throws {
        try context.saveChanges { try deletePlannedExercise(planned) }
    }

    func moveExercises(in day: ProgramDay, fromOffsets source: IndexSet, toOffset destination: Int) throws {
        let reordered = day.orderedExercises.moving(fromOffsets: source, toOffset: destination)
        try context.saveChanges { reordered.renumber() }
    }

    func replaceExercise(in planned: PlannedExercise, with exercise: Exercise) throws {
        try context.saveChanges { try applyReplacement(planned, with: exercise) }
    }

    func update(
        _ planned: PlannedExercise,
        sets: Int,
        repRange: RepRange,
        restRange: RestRange,
        loadIncrementKg: Double
    ) throws {
        guard Limits.sets.contains(sets) else {
            throw ProgramEditingError.invalidValue("Sets must be \(Limits.sets.lowerBound)–\(Limits.sets.upperBound).")
        }
        guard repRange.isValid, Limits.reps.contains(repRange.min), Limits.reps.contains(repRange.max) else {
            throw ProgramEditingError.invalidValue(
                "Reps must be \(Limits.reps.lowerBound)–\(Limits.reps.upperBound), with the minimum not above the maximum."
            )
        }
        guard restRange.isValid, Limits.restSeconds.contains(restRange.min), Limits.restSeconds.contains(restRange.max) else {
            throw ProgramEditingError.invalidValue(
                "Rest must be between \(DurationFormatting.clock(Limits.restSeconds.lowerBound)) and \(DurationFormatting.clock(Limits.restSeconds.upperBound)), ordered minimum ≤ target ≤ maximum."
            )
        }
        guard loadIncrementKg.isFinite, Limits.loadIncrementKg.contains(loadIncrementKg) else {
            throw ProgramEditingError.invalidValue("The load increment must be between 0.25 and 50 kg.")
        }
        try context.saveChanges {
            planned.targetSets = sets
            planned.repRange = repRange
            planned.restRange = restRange
            planned.loadIncrementKg = loadIncrementKg
        }
    }

    // MARK: - Building blocks (no save)

    /// Appends `exercise` to `day` with defaults for its category.
    func insertPlannedExercise(_ exercise: Exercise, into day: ProgramDay) throws -> PlannedExercise {
        let current = day.orderedExercises
        guard current.count < Limits.exercisesPerDay.upperBound else { throw ProgramEditingError.tooManyExercises }
        let defaults = try settings.current().trainingDefaults
        let planned = PlannedExercise(
            order: current.count,
            targetSets: TrainingDefaults.defaultSetCount,
            repRange: TrainingDefaults.repRange(for: exercise.category),
            restRange: defaults.restRange(for: exercise.category),
            loadIncrementKg: defaults.loadIncrementKg(for: exercise.category, primaryMuscle: exercise.primaryMuscle)
        )
        context.insert(planned)
        planned.exercise = exercise
        planned.day = day
        exercise.isArchived = false
        current.renumber()
        updateDerivedMuscleGroups(
            of: day,
            before: current.compactMap(\.exercise),
            after: current.compactMap(\.exercise) + [exercise]
        )
        return planned
    }

    /// Removes a planned exercise, refusing to empty the whole program.
    func deletePlannedExercise(_ planned: PlannedExercise) throws {
        guard let day = planned.day else {
            context.delete(planned)
            return
        }
        if let program = day.program, program.exerciseCount <= 1 {
            throw ProgramEditingError.lastExercise
        }
        let before = day.orderedExercises
        let remaining = before.filter { $0.persistentModelID != planned.persistentModelID }
        context.delete(planned)
        remaining.renumber()
        updateDerivedMuscleGroups(
            of: day,
            before: before.compactMap(\.exercise),
            after: remaining.compactMap(\.exercise)
        )
    }

    /// Points a slot at another exercise. A different category brings that
    /// category's default reps, rest and increment; otherwise the slot keeps
    /// its settings.
    func applyReplacement(_ planned: PlannedExercise, with exercise: Exercise) throws {
        if planned.exercise?.category != exercise.category {
            let defaults = try settings.current().trainingDefaults
            planned.repRange = TrainingDefaults.repRange(for: exercise.category)
            planned.restRange = defaults.restRange(for: exercise.category)
            planned.loadIncrementKg = defaults.loadIncrementKg(for: exercise.category, primaryMuscle: exercise.primaryMuscle)
        }
        let before = planned.day?.orderedExercises.compactMap(\.exercise) ?? []
        planned.exercise = exercise
        exercise.isArchived = false

        if let day = planned.day {
            updateDerivedMuscleGroups(of: day, before: before, after: day.orderedExercises.compactMap(\.exercise))
        }
    }

    /// Puts `ordered` first, in that order; the day's other exercises follow
    /// in their current order.
    func applyOrder(_ ordered: [PlannedExercise], to day: ProgramDay) {
        let dayID = day.persistentModelID
        let listed = ordered.filter { $0.day?.persistentModelID == dayID }
        let listedIDs = Set(listed.map(\.persistentModelID))
        let others = day.orderedExercises.filter { !listedIDs.contains($0.persistentModelID) }
        (listed + others).renumber()
    }

    // MARK: - Helpers

    /// A day's focus follows its exercises, unless the user (or an imported
    /// file) set a custom focus, which is kept.
    private func updateDerivedMuscleGroups(of day: ProgramDay, before: [Exercise], after: [Exercise]) {
        let derivedBefore = before.map(\.primaryMuscle).uniquedPreservingOrder
        guard day.muscleGroups == derivedBefore else { return }
        day.muscleGroups = after.map(\.primaryMuscle).uniquedPreservingOrder
    }

    private func validatedName(_ name: String, label: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Limits.nameLength.contains(trimmed.count) else {
            throw ProgramEditingError.invalidName(
                "\(label) must be \(Limits.nameLength.lowerBound)–\(Limits.nameLength.upperBound) characters."
            )
        }
        return trimmed
    }
}
