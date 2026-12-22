import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Exercises the SwiftData side of program import/export against an
/// in-memory store.
@MainActor
@Suite("Program import, export and seeding")
struct ProgramTransferServiceTests {
    private let container: ModelContainer
    private let services: AppServices

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        services = AppServices(context: container.mainContext)
    }

    private var sampleDocument: ProgramDocument {
        ProgramDocument(name: "Push Pull", days: [
            .init(name: "Push", exercises: [
                .init(name: "Bench Press", primaryMuscle: .chest, equipment: .barbell,
                      category: .heavyCompound, sets: 3, repRange: RepRange(min: 6, max: 10)),
                .init(name: "Lateral Raise", primaryMuscle: .shoulders, equipment: .dumbbell,
                      category: .isolation, sets: 4, repRange: RepRange(min: 12, max: 15)),
            ]),
            .init(name: "Pull", exercises: [
                .init(name: "Barbell Row", primaryMuscle: .back, equipment: .barbell,
                      category: .heavyCompound, sets: 3, repRange: RepRange(min: 6, max: 10),
                      restSeconds: RestRange(min: 150, target: 200, max: 240), loadIncrementKg: 1.25),
            ]),
        ])
    }

    @Test("Seeding creates the built-in programs exactly once, Upper/Lower active")
    func seeding() throws {
        try services.seedIfNeeded()
        try services.seedIfNeeded()

        let programs = try services.programs.allPrograms()
        #expect(programs.map(\.name) == [DefaultProgram.name, Vi01Program.name])
        #expect(programs.filter(\.isActive).count == 1)
        let program = try #require(programs.first)
        #expect(program.name == DefaultProgram.name)
        #expect(program.isActive)
        #expect(program.orderedDays.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(try services.settings.current().seedVersion == SeedDataService.currentSeedVersion)
    }

    @Test("Deleting the seeded programs does not bring them back")
    func seedNotRecreated() throws {
        try services.seedIfNeeded()
        for program in try services.programs.allPrograms() {
            try services.programs.delete(program)
        }
        try services.seedIfNeeded()
        #expect(try services.programs.count() == 0)
    }

    @Test("An existing install gains vi.01 and keeps training its own program")
    func seedAddsVi01ToExistingInstall() throws {
        // As left by seed version 1, with the built-in program since deleted.
        try services.settings.current().seedVersion = 1
        try services.programTransfer.importProgram(sampleDocument, makeActive: true)

        try services.seedIfNeeded()

        #expect(try services.programs.allPrograms().map(\.name) == ["Push Pull", Vi01Program.name])
        #expect(try services.programs.activeProgram()?.name == "Push Pull")
        #expect(try services.settings.current().seedVersion == SeedDataService.currentSeedVersion)
    }

    @Test("vi.01 is stored as designed and shares the library with Upper/Lower")
    func vi01RoundTrip() throws {
        try services.seedIfNeeded()
        let program = try #require(try services.programs.allPrograms().first { $0.name == Vi01Program.name })
        #expect(services.programTransfer.exportDocument(for: program) == Vi01Program.document)
    }

    @Test("Import keeps day and exercise order and resolves defaults")
    func importOrderAndDefaults() throws {
        let program = try services.programTransfer.importProgram(sampleDocument, makeActive: true)

        #expect(program.orderedDays.map(\.name) == ["Push", "Pull"])
        let push = try #require(program.orderedDays.first)
        #expect(push.orderedExercises.compactMap(\.exercise?.name) == ["Bench Press", "Lateral Raise"])
        #expect(push.muscleGroups == [.chest, .shoulders])

        let bench = try #require(push.orderedExercises.first)
        #expect(bench.restRange == RestRange(min: 120, target: 180, max: 240))
        #expect(bench.loadIncrementKg == 2.5)
        #expect(bench.targetSets == 3)
        #expect(bench.repRange == RepRange(min: 6, max: 10))

        let row = try #require(program.orderedDays.last?.orderedExercises.first)
        #expect(row.restRange == RestRange(min: 150, target: 200, max: 240))
        #expect(row.loadIncrementKg == 1.25)
    }

    @Test("Imported exercises reuse the library by name")
    func reusesLibrary() throws {
        try services.seedIfNeeded()
        let before = try services.exercises.all().count

        var document = sampleDocument
        document.days[0].exercises[0].name = "barbell  bench press"
        let preview = try services.programTransfer.preview(document)
        #expect(preview.matchedExerciseNames == ["barbell  bench press", "Lateral Raise", "Barbell Row"])
        #expect(preview.newExerciseNames.isEmpty)

        try services.programTransfer.importProgram(document, makeActive: false)
        #expect(try services.exercises.all().count == before)
    }

    @Test("Only one program is active at a time")
    func singleActiveProgram() throws {
        try services.seedIfNeeded()
        let imported = try services.programTransfer.importProgram(sampleDocument, makeActive: true)
        let programs = try services.programs.allPrograms()
        #expect(programs.filter(\.isActive).map(\.name) == [imported.name])
        #expect(programs.first?.name == imported.name)
    }

    @Test("Export → import round-trips the seed program")
    func exportRoundTrip() throws {
        try services.seedIfNeeded()
        let program = try #require(try services.programs.activeProgram())

        let data = try services.programTransfer.exportData(for: program)
        let decoded = try ProgramDocumentCodec.decode(data)
        #expect(decoded == DefaultProgram.document)
    }

    @Test("Invalid documents are rejected and nothing is saved")
    func invalidDocumentRejected() throws {
        var document = sampleDocument
        document.days[0].exercises[0].sets = 0
        #expect(throws: ProgramTransferError.self) {
            _ = try services.programTransfer.importProgram(document, makeActive: true)
        }
        #expect(try services.programs.count() == 0)
        #expect(try services.exercises.all().isEmpty)
    }

    @Test("Deleting a program keeps the exercise library")
    func deleteKeepsExercises() throws {
        let program = try services.programTransfer.importProgram(sampleDocument, makeActive: true)
        try services.programs.delete(program)
        #expect(try services.programs.activeProgram() == nil)
        #expect(try services.exercises.all().count == 3)
    }
}
