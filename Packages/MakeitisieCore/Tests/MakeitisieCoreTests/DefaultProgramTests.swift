import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Default program")
struct DefaultProgramTests {
    private let document = DefaultProgram.document

    @Test("Four rotating Upper/Lower days")
    func structure() {
        #expect(document.days.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(document.days.allSatisfy { !$0.exercises.isEmpty })
    }

    @Test("Every field is explicit so the seed doubles as a reference file")
    func explicitFields() {
        for day in document.days {
            #expect(day.muscleGroups?.isEmpty == false)
            for exercise in day.exercises {
                #expect(exercise.equipment != nil)
                #expect(exercise.restSeconds != nil)
                #expect(exercise.loadIncrementKg != nil)
            }
        }
    }

    @Test("Rest ranges match each exercise's category")
    func restMatchesCategory() {
        let defaults = TrainingDefaults.evidenceBased
        for exercise in document.days.flatMap(\.exercises) {
            #expect(exercise.restSeconds == defaults.restRange(for: exercise.category), "\(exercise.name)")
        }
    }

    @Test("Main lifts are classified as heavy compounds")
    func heavyCompounds() {
        let heavy = Set(document.days.flatMap(\.exercises).filter { $0.category == .heavyCompound }.map(\.name))
        #expect(heavy.isSuperset(of: ["Back Squat", "Barbell Bench Press", "Deadlift", "Barbell Row", "Overhead Press"]))
    }

    @Test("Lower-body compounds progress by 5 kg, everything else by 2.5 kg")
    func increments() {
        let squat = document.days.flatMap(\.exercises).first { $0.name == "Back Squat" }
        let curl = document.days.flatMap(\.exercises).first { $0.name == "Dumbbell Curl" }
        #expect(squat?.loadIncrementKg == 5)
        #expect(curl?.loadIncrementKg == 2.5)
    }
}
