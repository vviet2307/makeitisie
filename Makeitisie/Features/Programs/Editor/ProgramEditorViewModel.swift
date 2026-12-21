import Foundation
import MakeitisieCore
import Observation

/// Edits a program's name, notes and days. Text fields keep a local draft and
/// are committed on submit or when the screen closes; structural changes are
/// saved immediately.
@MainActor
@Observable
final class ProgramEditorViewModel {
    let program: Program
    var name: String
    var notes: String
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var errorAlert = ErrorAlert()

    private let editing: ProgramEditingService

    init(program: Program, services: AppServices) {
        self.program = program
        self.editing = services.programEditing
        self.name = program.name
        self.notes = program.notes ?? ""
    }

    var days: [ProgramDay] { program.orderedDays }

    var nextDayName: String? { program.nextDay?.name }

    func isNextDay(_ day: ProgramDay) -> Bool {
        program.nextDay?.persistentModelID == day.persistentModelID
    }

    func commitName() {
        guard name != program.name else { return }
        do {
            try editing.rename(program, to: name)
            name = program.name
        } catch {
            name = program.name
            errorAlert.show(error)
        }
    }

    func commitNotes() {
        guard notes != (program.notes ?? "") else { return }
        do {
            try editing.setNotes(notes, for: program)
            notes = program.notes ?? ""
        } catch {
            errorAlert.show(error)
        }
    }

    func addDay(named dayName: String) {
        perform { _ = try editing.addDay(named: dayName, to: program) }
    }

    func moveDays(fromOffsets source: IndexSet, toOffset destination: Int) {
        perform { try editing.moveDays(in: program, fromOffsets: source, toOffset: destination) }
    }

    func delete(_ day: ProgramDay) {
        perform {
            try editing.deleteDay(day)
            deletedCount += 1
        }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorAlert.show(error)
        }
    }
}

/// Edits one day: its name, its exercises and their order.
@MainActor
@Observable
final class ProgramDayEditorViewModel {
    let day: ProgramDay
    var name: String
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var errorAlert = ErrorAlert()

    private let editing: ProgramEditingService

    init(day: ProgramDay, services: AppServices) {
        self.day = day
        self.editing = services.programEditing
        self.name = day.name
    }

    var exercises: [PlannedExercise] { day.orderedExercises }

    var isNextDay: Bool {
        day.program?.nextDay?.persistentModelID == day.persistentModelID
    }

    func commitName() {
        guard name != day.name else { return }
        do {
            try editing.rename(day, to: name)
            name = day.name
        } catch {
            name = day.name
            errorAlert.show(error)
        }
    }

    func add(_ exercise: Exercise) {
        perform { _ = try editing.addExercise(exercise, to: day) }
    }

    func moveExercises(fromOffsets source: IndexSet, toOffset destination: Int) {
        perform { try editing.moveExercises(in: day, fromOffsets: source, toOffset: destination) }
    }

    func deleteExercises(atOffsets offsets: IndexSet) {
        let current = exercises
        let targets = offsets.compactMap { current.indices.contains($0) ? current[$0] : nil }
        perform {
            for planned in targets {
                try editing.removeExercise(planned)
            }
            deletedCount += 1
        }
    }

    func makeNextDay() {
        perform { try editing.setNextDay(day) }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            errorAlert.show(error)
        }
    }
}

/// Edits one planned exercise. Every change is validated and saved at once;
/// a rejected change leaves the stored values untouched.
@MainActor
@Observable
final class PlannedExerciseEditorViewModel {
    typealias Limits = ProgramDocumentValidator.Limits
    static let restStepSeconds = 15

    let planned: PlannedExercise
    private(set) var weightUnit: WeightUnit = .kg
    var errorAlert = ErrorAlert()

    private let editing: ProgramEditingService
    private let settings: SettingsRepository

    init(planned: PlannedExercise, services: AppServices) {
        self.planned = planned
        self.editing = services.programEditing
        self.settings = services.settings
    }

    func load() {
        do {
            weightUnit = try settings.current().weightUnit
        } catch {
            errorAlert.show(error)
        }
    }

    var exerciseName: String { planned.exercise?.name ?? "Exercise" }

    var sets: Int {
        get { planned.targetSets }
        set { apply(sets: newValue) }
    }

    var repMin: Int {
        get { planned.repMin }
        set { apply(repRange: RepRange(min: newValue, max: planned.repMax)) }
    }

    var repMax: Int {
        get { planned.repMax }
        set { apply(repRange: RepRange(min: planned.repMin, max: newValue)) }
    }

    var restMin: Int {
        get { planned.restMin }
        set { apply(restRange: RestRange(min: newValue, target: planned.restTarget, max: planned.restMax)) }
    }

    var restTarget: Int {
        get { planned.restTarget }
        set { apply(restRange: RestRange(min: planned.restMin, target: newValue, max: planned.restMax)) }
    }

    var restMax: Int {
        get { planned.restMax }
        set { apply(restRange: RestRange(min: planned.restMin, target: planned.restTarget, max: newValue)) }
    }

    /// Load increment in the display unit, snapped to the unit's options.
    var increment: Double {
        get { weightUnit.closestIncrementOption(toKilograms: planned.loadIncrementKg) }
        set { apply(loadIncrementKg: weightUnit.toKilograms(newValue)) }
    }

    func incrementLabel(_ value: Double) -> String {
        WeightFormatter.string(fromKilograms: weightUnit.toKilograms(value), unit: weightUnit)
    }

    func replaceExercise(with exercise: Exercise) {
        do {
            try editing.replaceExercise(in: planned, with: exercise)
        } catch {
            errorAlert.show(error)
        }
    }

    /// Restores the evidence-based rest range for the exercise's category
    /// (as configured in Settings).
    func resetRestToDefault() {
        guard let category = planned.exercise?.category else { return }
        do {
            let range = try settings.current().trainingDefaults.restRange(for: category)
            apply(restRange: range)
        } catch {
            errorAlert.show(error)
        }
    }

    private func apply(
        sets: Int? = nil,
        repRange: RepRange? = nil,
        restRange: RestRange? = nil,
        loadIncrementKg: Double? = nil
    ) {
        do {
            try editing.update(
                planned,
                sets: sets ?? planned.targetSets,
                repRange: repRange ?? planned.repRange,
                restRange: restRange ?? planned.restRange,
                loadIncrementKg: loadIncrementKg ?? planned.loadIncrementKg
            )
        } catch {
            errorAlert.show(error)
        }
    }
}
