import Foundation
import Testing
@testable import MakeitisieCore

@Suite("vi.01 program")
struct Vi01ProgramTests {
    private let document = Vi01Program.document

    /// Working sets a week for each primary muscle (one pass of the rotation).
    private var weeklySets: [MuscleGroup: Int] {
        document.days.flatMap(\.exercises).reduce(into: [:]) { $0[$1.primaryMuscle, default: 0] += $1.sets }
    }

    @Test("Valid, and survives a round trip through the file format")
    func validDocument() throws {
        #expect(ProgramDocumentValidator.validate(document).isEmpty)
        #expect(try ProgramDocumentCodec.decode(ProgramDocumentCodec.encode(document)) == document)
    }

    @Test("Weekly direct sets match the volume documented in the README")
    func weeklyVolume() {
        #expect(weeklySets == [
            .chest: 10, .back: 12, .shoulders: 6, .triceps: 6, .biceps: 6,
            .quads: 12, .hamstrings: 9, .calves: 6,
        ])
    }

    @Test("Every muscle is trained on two days of the rotation")
    func frequency() {
        for muscle in weeklySets.keys {
            let days = document.days.filter { day in day.exercises.contains { $0.primaryMuscle == muscle } }
            #expect(days.count == 2, "\(muscle.displayName)")
        }
    }

    /// Imports match the library by name and keep the existing definition, so
    /// a mismatch here would silently change one of the two programs.
    @Test("Exercises shared with Upper/Lower are defined the same way")
    func sharedDefinitions() {
        let builtIn = DefaultProgram.document.days.flatMap(\.exercises)
        for exercise in document.days.flatMap(\.exercises) {
            let key = ExerciseNameKey.make(exercise.name)
            guard let shared = builtIn.first(where: { ExerciseNameKey.make($0.name) == key }) else { continue }
            #expect(exercise.primaryMuscle == shared.primaryMuscle, "\(exercise.name)")
            #expect(exercise.equipment == shared.equipment, "\(exercise.name)")
            #expect(exercise.category == shared.category, "\(exercise.name)")
        }
    }
}
