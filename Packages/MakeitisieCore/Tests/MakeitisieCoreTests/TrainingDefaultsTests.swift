import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Training defaults and ranges")
struct TrainingDefaultsTests {
    private let defaults = TrainingDefaults.evidenceBased

    @Test("Evidence-based rest ranges per category")
    func restRanges() {
        #expect(defaults.restRange(for: .heavyCompound) == RestRange(min: 120, target: 180, max: 240))
        #expect(defaults.restRange(for: .accessoryCompound) == RestRange(min: 90, target: 120, max: 180))
        #expect(defaults.restRange(for: .isolation) == RestRange(min: 60, target: 90, max: 120))
        for category in ExerciseCategory.allCases {
            #expect(defaults.restRange(for: category).isValid)
        }
    }

    @Test("Lower-body compounds use the bigger increment", arguments: [
        (ExerciseCategory.heavyCompound, MuscleGroup.quads, 5.0),
        (.accessoryCompound, .glutes, 5.0),
        (.heavyCompound, .hamstrings, 5.0),
        (.isolation, .quads, 2.5),
        (.isolation, .calves, 2.5),
        (.heavyCompound, .chest, 2.5),
        (.accessoryCompound, .back, 2.5),
    ])
    func increments(category: ExerciseCategory, muscle: MuscleGroup, expected: Double) {
        #expect(defaults.loadIncrementKg(for: category, primaryMuscle: muscle) == expected)
    }

    @Test("Rest status boundaries are inclusive of min and max")
    func restStatus() {
        let range = RestRange(min: 120, target: 180, max: 240)
        #expect(range.status(forRestSeconds: 119.9) == .under)
        #expect(range.status(forRestSeconds: 120) == .inRange)
        #expect(range.status(forRestSeconds: 240) == .inRange)
        #expect(range.status(forRestSeconds: 240.1) == .over)
        #expect(range.formatted == "2:00–4:00")
    }

    @Test("Rep range helpers")
    func repRange() {
        let range = RepRange(min: 8, max: 12)
        #expect(range.contains(8) && range.contains(12) && !range.contains(13))
        #expect(range.formatted == "8–12")
        #expect(RepRange(min: 5, max: 5).formatted == "5")
        #expect(!RepRange(min: 9, max: 8).isValid)
    }

    @Test("Exercise categories know whether they are compound")
    func compound() {
        #expect(ExerciseCategory.heavyCompound.isCompound)
        #expect(ExerciseCategory.accessoryCompound.isCompound)
        #expect(!ExerciseCategory.isolation.isCompound)
    }

    @Test("Muscle group lists are de-duplicated in order")
    func muscleGroups() {
        let groups: [MuscleGroup] = [.chest, .triceps, .chest, .shoulders]
        #expect(groups.uniquedPreservingOrder == [.chest, .triceps, .shoulders])
        #expect([MuscleGroup.chest, .shoulders].displayList == "Chest / Shoulders")
    }

    @Test("Exercise name keys ignore case, accents and spacing")
    func nameKeys() {
        #expect(ExerciseNameKey.make("  Bench   Press ") == ExerciseNameKey.make("bench press"))
        #expect(ExerciseNameKey.make("Développé couché") == ExerciseNameKey.make("developpe couche"))
        #expect(ExerciseNameKey.make("Squat") != ExerciseNameKey.make("Front Squat"))
    }

    @Test("Attendance kinds combine into both")
    func attendanceKinds() {
        #expect(AttendanceKind.lift.combined(with: .cardio) == .both)
        #expect(AttendanceKind.lift.combined(with: .lift) == .lift)
        #expect(AttendanceKind.both.combined(with: .cardio) == .both)
    }
}
