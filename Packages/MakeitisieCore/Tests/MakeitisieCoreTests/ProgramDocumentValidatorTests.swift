import Foundation
import Testing
@testable import MakeitisieCore

@Suite("ProgramDocumentValidator")
struct ProgramDocumentValidatorTests {
    private func exercise(
        _ name: String = "Bench Press",
        muscle: MuscleGroup = .chest,
        category: ExerciseCategory = .heavyCompound,
        equipment: Equipment? = .barbell,
        sets: Int = 3,
        reps: RepRange = RepRange(min: 6, max: 10),
        rest: RestRange? = nil,
        increment: Double? = nil
    ) -> ProgramDocument.ExerciseEntry {
        .init(
            name: name,
            primaryMuscle: muscle,
            equipment: equipment,
            category: category,
            sets: sets,
            repRange: reps,
            restSeconds: rest,
            loadIncrementKg: increment
        )
    }

    private func document(_ exercises: [ProgramDocument.ExerciseEntry], name: String = "Test") -> ProgramDocument {
        ProgramDocument(name: name, days: [.init(name: "Day", exercises: exercises)])
    }

    private func paths(_ document: ProgramDocument) -> [String] {
        ProgramDocumentValidator.validate(document).map(\.path)
    }

    @Test("The seed program is valid")
    func seedIsValid() {
        #expect(ProgramDocumentValidator.validate(DefaultProgram.document).isEmpty)
    }

    @Test("A program needs a name")
    func emptyName() {
        #expect(paths(document([exercise()], name: "   ")) == ["name"])
    }

    @Test("A program needs at least one day and at most 14")
    func dayCount() {
        #expect(paths(ProgramDocument(name: "x", days: [])) == ["days"])
        let tooMany = (0..<15).map { ProgramDocument.DayEntry(name: "D\($0)", exercises: [exercise()]) }
        #expect(paths(ProgramDocument(name: "x", days: tooMany)) == ["days"])
    }

    @Test("Empty days are allowed but the program needs one exercise")
    func emptyDays() {
        let program = ProgramDocument(name: "x", days: [
            .init(name: "Mobility", exercises: []),
            .init(name: "Push", exercises: [exercise()]),
        ])
        #expect(ProgramDocumentValidator.validate(program).isEmpty)
        #expect(paths(ProgramDocument(name: "x", days: [.init(name: "A", exercises: [])])) == ["days"])
    }

    @Test("Sets must be 1–12", arguments: [0, 13, -1])
    func invalidSets(sets: Int) {
        #expect(paths(document([exercise(sets: sets)])) == ["days[0].exercises[0].sets"])
    }

    @Test("Rep range must be ordered and positive", arguments: [
        RepRange(min: 0, max: 8),
        RepRange(min: 12, max: 8),
        RepRange(min: 5, max: 101),
    ])
    func invalidReps(reps: RepRange) {
        #expect(paths(document([exercise(reps: reps)])) == ["days[0].exercises[0].repRange"])
    }

    @Test("Rest range must be ordered and within 15–900 s", arguments: [
        RestRange(min: 10, target: 60, max: 90),
        RestRange(min: 120, target: 100, max: 240),
        RestRange(min: 60, target: 90, max: 1_000),
        RestRange(min: 120, target: 300, max: 240),
    ])
    func invalidRest(rest: RestRange) {
        #expect(paths(document([exercise(rest: rest)])) == ["days[0].exercises[0].restSeconds"])
    }

    @Test("Load increment must be 0.25–50 kg", arguments: [0, 0.1, 51, Double.nan, -2.5])
    func invalidIncrement(increment: Double) {
        #expect(paths(document([exercise(increment: increment)])) == ["days[0].exercises[0].loadIncrementKg"])
    }

    @Test("Micro-plate increments are accepted")
    func microPlates() {
        #expect(ProgramDocumentValidator.validate(document([exercise(increment: 1.25)])).isEmpty)
    }

    @Test("The same exercise name must keep the same definition across days")
    func conflictingDefinitions() {
        let program = ProgramDocument(name: "x", days: [
            .init(name: "A", exercises: [exercise("Bench Press")]),
            .init(name: "B", exercises: [exercise("bench  press", category: .accessoryCompound)]),
        ])
        let issues = ProgramDocumentValidator.validate(program)
        #expect(issues.map(\.path) == ["days[1].exercises[0]"])
        #expect(issues.first?.message.contains("days[0].exercises[0]") == true)
    }

    @Test("Repeating an exercise with the same definition is fine")
    func repeatedExercise() {
        let program = ProgramDocument(name: "x", days: [
            .init(name: "A", exercises: [exercise("Bench Press", sets: 3)]),
            .init(name: "B", exercises: [exercise("Bench Press", sets: 5)]),
        ])
        #expect(ProgramDocumentValidator.validate(program).isEmpty)
    }

    @Test("Wrong format marker and version are reported")
    func headerFields() {
        var program = document([exercise()])
        program.format = "other"
        program.schemaVersion = 2
        #expect(paths(program) == ["format", "schemaVersion"])
    }
}
