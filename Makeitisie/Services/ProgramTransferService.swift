import Foundation
import MakeitisieCore
import SwiftData

/// What an import will do, shown on the preview screen before saving.
struct ProgramImportPreview {
    let document: ProgramDocument
    /// Names already in the exercise library: their history carries over.
    let matchedExerciseNames: [String]
    /// Names that will be added to the exercise library.
    let newExerciseNames: [String]

    var dayCount: Int { document.days.count }
    var exerciseSlotCount: Int { document.exerciseCount }
}

/// Converts between stored programs and the portable `ProgramDocument` format.
///
/// Used for user imports, exports and seeding, so every program enters the
/// store through the same validated path.
@MainActor
final class ProgramTransferService {
    private let context: ModelContext
    private let programs: ProgramRepository
    private let exercises: ExerciseRepository
    private let settings: SettingsRepository

    init(
        context: ModelContext,
        programs: ProgramRepository,
        exercises: ExerciseRepository,
        settings: SettingsRepository
    ) {
        self.context = context
        self.programs = programs
        self.exercises = exercises
        self.settings = settings
    }

    // MARK: - Import

    func preview(_ document: ProgramDocument) throws -> ProgramImportPreview {
        let library = try exercises.libraryIndex()
        let names = document.uniqueExerciseNames
        return ProgramImportPreview(
            document: document,
            matchedExerciseNames: names.filter { library[ExerciseNameKey.make($0)] != nil },
            newExerciseNames: names.filter { library[ExerciseNameKey.make($0)] == nil }
        )
    }

    /// Validates and saves `document` as a new program. Nothing is saved if
    /// anything fails.
    /// - Throws: `ProgramTransferError.validationFailed` or a SwiftData error.
    @discardableResult
    func importProgram(_ document: ProgramDocument, makeActive: Bool) throws -> Program {
        let normalized = document.normalized()
        let issues = ProgramDocumentValidator.validate(normalized)
        guard issues.isEmpty else { throw ProgramTransferError.validationFailed(issues) }

        do {
            let defaults = try settings.current().trainingDefaults
            let program = try buildProgram(from: normalized, defaults: defaults)
            if makeActive {
                try programs.setActive(program)
            } else {
                try context.save()
            }
            return program
        } catch {
            context.rollback()
            throw error
        }
    }

    private func buildProgram(from document: ProgramDocument, defaults: TrainingDefaults) throws -> Program {
        var library = try exercises.libraryIndex()
        let program = Program(name: document.name, notes: document.notes)
        programs.insert(program)

        for (dayIndex, dayEntry) in document.days.enumerated() {
            let day = ProgramDay(
                name: dayEntry.name,
                order: dayIndex,
                muscleGroups: dayEntry.resolvedMuscleGroups
            )
            context.insert(day)
            day.program = program

            for (exerciseIndex, entry) in dayEntry.exercises.enumerated() {
                let planned = PlannedExercise(
                    order: exerciseIndex,
                    targetSets: entry.sets,
                    repRange: entry.repRange,
                    restRange: entry.resolvedRestRange(using: defaults),
                    loadIncrementKg: entry.resolvedLoadIncrementKg(using: defaults)
                )
                context.insert(planned)
                planned.exercise = resolveExercise(for: entry, in: &library)
                planned.day = day
            }
        }
        return program
    }

    /// Reuses a library exercise with the same name (so history continues), or
    /// creates one. Re-importing an archived exercise brings it back.
    private func resolveExercise(
        for entry: ProgramDocument.ExerciseEntry,
        in library: inout [String: Exercise]
    ) -> Exercise {
        let key = ExerciseNameKey.make(entry.name)
        if let existing = library[key] {
            existing.isArchived = false
            return existing
        }
        let created = exercises.insert(
            name: entry.name,
            primaryMuscle: entry.primaryMuscle,
            equipment: entry.resolvedEquipment,
            category: entry.category
        )
        library[key] = created
        return created
    }

    // MARK: - Export

    /// A self-contained document: every optional field is written explicitly.
    func exportDocument(for program: Program) -> ProgramDocument {
        ProgramDocument(
            name: program.name,
            notes: program.notes,
            days: program.orderedDays.map { day in
                ProgramDocument.DayEntry(
                    name: day.name,
                    muscleGroups: day.muscleGroups,
                    exercises: day.orderedExercises.compactMap(exportEntry(for:))
                )
            }
        )
    }

    func exportData(for program: Program) throws -> Data {
        try ProgramDocumentCodec.encode(exportDocument(for: program))
    }

    private func exportEntry(for planned: PlannedExercise) -> ProgramDocument.ExerciseEntry? {
        guard let exercise = planned.exercise else { return nil }
        return ProgramDocument.ExerciseEntry(
            name: exercise.name,
            primaryMuscle: exercise.primaryMuscle,
            equipment: exercise.equipment,
            category: exercise.category,
            sets: planned.targetSets,
            repRange: planned.repRange,
            restSeconds: planned.restRange,
            loadIncrementKg: planned.loadIncrementKg
        )
    }
}
