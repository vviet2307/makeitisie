import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Program editor operations against the seeded Upper/Lower 4-Day program.
@MainActor
@Suite("Program editing")
struct ProgramEditingServiceTests {
    private let container: ModelContainer
    private let services: AppServices

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        let defaults = try #require(UserDefaults(suiteName: "ProgramEditingServiceTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, timerDefaults: defaults)
        try services.seedIfNeeded()
    }

    private var editing: ProgramEditingService { services.programEditing }

    private func program() throws -> Program {
        try #require(try services.programs.activeProgram())
    }

    private func dayNames(_ program: Program) -> [String] {
        program.orderedDays.map(\.name)
    }

    @Test("Names are trimmed and validated")
    func names() throws {
        let program = try program()
        try editing.rename(program, to: "  My Split  ")
        #expect(program.name == "My Split")
        #expect(throws: ProgramEditingError.self) { try editing.rename(program, to: "   ") }
        #expect(throws: ProgramEditingError.self) {
            try editing.rename(program, to: String(repeating: "x", count: 81))
        }
        #expect(program.name == "My Split")

        try editing.setNotes("  ", for: program)
        #expect(program.notes == nil)
    }

    @Test("Adding, moving and deleting days keeps the rotation on the same next day")
    func days() throws {
        let program = try program()
        let lowerA = program.orderedDays[1]
        try editing.setNextDay(lowerA)
        #expect(program.nextDay?.name == "Lower A")

        let added = try editing.addDay(named: "Arms", to: program)
        #expect(added.order == 4)
        #expect(dayNames(program) == ["Upper A", "Lower A", "Upper B", "Lower B", "Arms"])

        try editing.moveDays(in: program, fromOffsets: IndexSet(integer: 4), toOffset: 0)
        #expect(dayNames(program) == ["Arms", "Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(program.nextDay?.name == "Lower A")

        try editing.deleteDay(lowerA)
        #expect(dayNames(program) == ["Arms", "Upper A", "Upper B", "Lower B"])
        #expect(program.orderedDays.map(\.order) == [0, 1, 2, 3])
        // The deleted day was next, so the day after it takes its place.
        #expect(program.nextDay?.name == "Upper B")
    }

    @Test("The last day and the last exercise can't be deleted")
    func lastItems() throws {
        let program = try program()
        for day in program.orderedDays.dropFirst() {
            try editing.deleteDay(day)
        }
        let onlyDay = try #require(program.orderedDays.first)
        #expect(throws: ProgramEditingError.lastDay) { try editing.deleteDay(onlyDay) }

        let slots = onlyDay.orderedExercises
        for slot in slots.dropLast() {
            try editing.removeExercise(slot)
        }
        let lastSlot = try #require(onlyDay.orderedExercises.first)
        #expect(throws: ProgramEditingError.lastExercise) { try editing.removeExercise(lastSlot) }
        #expect(onlyDay.exercises.count == 1)
    }

    @Test("Exercise settings are validated as one unit")
    func updateSlot() throws {
        let slot = try #require(try program().orderedDays.first?.orderedExercises.first)
        try editing.update(
            slot,
            sets: 4,
            repRange: RepRange(min: 5, max: 8),
            restRange: RestRange(min: 150, target: 180, max: 210),
            loadIncrementKg: 1.25
        )
        #expect(slot.targetSets == 4)
        #expect(slot.repRange == RepRange(min: 5, max: 8))
        #expect(slot.restRange == RestRange(min: 150, target: 180, max: 210))
        #expect(slot.loadIncrementKg == 1.25)

        #expect(throws: ProgramEditingError.self) {
            try editing.update(slot, sets: 4, repRange: RepRange(min: 9, max: 8),
                               restRange: slot.restRange, loadIncrementKg: 1.25)
        }
        #expect(throws: ProgramEditingError.self) {
            try editing.update(slot, sets: 13, repRange: slot.repRange,
                               restRange: slot.restRange, loadIncrementKg: 1.25)
        }
        #expect(throws: ProgramEditingError.self) {
            try editing.update(slot, sets: 4, repRange: slot.repRange,
                               restRange: RestRange(min: 200, target: 180, max: 210), loadIncrementKg: 1.25)
        }
        #expect(slot.targetSets == 4)
    }

    @Test("A day's focus follows its exercises unless it was customised")
    func derivedFocus() throws {
        let program = try program()
        let day = try editing.addDay(named: "Arms", to: program)
        let curl = try services.exercises.create(name: "Cable Curl", primaryMuscle: .biceps, equipment: .cable, category: .isolation)
        let pushdown = try services.exercises.create(
            name: "Rope Pushdown", primaryMuscle: .triceps, equipment: .cable, category: .isolation
        )

        let curlSlot = try editing.addExercise(curl, to: day)
        try editing.addExercise(pushdown, to: day)
        #expect(day.muscleGroups == [.biceps, .triceps])
        #expect(curlSlot.restRange == TrainingDefaults.evidenceBased.restRange(for: .isolation))
        #expect(curlSlot.repRange == TrainingDefaults.repRange(for: .isolation))

        try editing.moveExercises(in: day, fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(day.orderedExercises.compactMap { $0.exercise?.name } == ["Rope Pushdown", "Cable Curl"])

        // A focus that doesn't match the exercises (as set by an imported file) is kept.
        let custom = try editing.addDay(named: "Pump", to: program)
        custom.muscleGroups = [.fullBody]
        try editing.addExercise(curl, to: custom)
        #expect(custom.muscleGroups == [.fullBody])
    }

    @Test("Replacing an exercise of another category brings that category's defaults")
    func replace() throws {
        let slot = try #require(try program().orderedDays.first?.orderedExercises.first)
        let fly = try services.exercises.create(name: "Cable Fly", primaryMuscle: .chest, equipment: .cable, category: .isolation)
        try editing.replaceExercise(in: slot, with: fly)
        #expect(slot.exercise?.name == "Cable Fly")
        #expect(slot.repRange == TrainingDefaults.repRange(for: .isolation))
        #expect(slot.restRange == TrainingDefaults.evidenceBased.restRange(for: .isolation))
    }

    @Test("Creating an exercise that already exists returns the library one")
    func libraryDeduplication() throws {
        let existing = try services.exercises.create(
            name: "barbell  bench press", primaryMuscle: .chest, equipment: .barbell, category: .heavyCompound
        )
        #expect(existing.name == "Barbell Bench Press")
        #expect(throws: ExerciseLibraryError.self) {
            _ = try services.exercises.create(name: " ", primaryMuscle: .chest, equipment: .barbell, category: .isolation)
        }
    }
}
