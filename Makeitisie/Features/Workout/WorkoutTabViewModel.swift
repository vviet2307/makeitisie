import Foundation
import MakeitisieCore
import SwiftData

/// Display-ready summary of the next program day.
struct TodayPlan: Equatable {
    struct ExerciseSummary: Identifiable, Equatable {
        let id: PersistentIdentifier
        let name: String
        let category: ExerciseCategory
        let targetSets: Int
        let repRange: RepRange
        let restRange: RestRange

        /// "3 × 8–12"
        var setsAndReps: String { "\(targetSets) × \(repRange.formatted)" }
    }

    let programName: String
    let dayName: String
    /// 1-based position in the rotation.
    let dayNumber: Int
    let dayCount: Int
    let muscleGroups: [MuscleGroup]
    let exercises: [ExerciseSummary]

    /// "Day 2 / 4"
    var dayPosition: String { "Day \(dayNumber) / \(dayCount)" }

    /// "Upper A: Chest / Back / Shoulders"
    var focus: String {
        muscleGroups.isEmpty ? dayName : "\(dayName): \(muscleGroups.displayList)"
    }
}

@MainActor
@Observable
final class WorkoutTabViewModel {
    enum LiftState: Equatable {
        case loading
        case noActiveProgram
        case emptyProgram(name: String)
        case ready(TodayPlan)
        case failed(String)
    }

    private(set) var liftState: LiftState = .loading

    private let programs: ProgramRepository

    init(programs: ProgramRepository) {
        self.programs = programs
    }

    func load() {
        do {
            guard let program = try programs.activeProgram() else {
                liftState = .noActiveProgram
                return
            }
            guard let plan = Self.makePlan(for: program) else {
                liftState = .emptyProgram(name: program.name)
                return
            }
            liftState = .ready(plan)
        } catch {
            liftState = .failed(error.localizedDescription)
        }
    }

    private static func makePlan(for program: Program) -> TodayPlan? {
        let days = program.orderedDays
        guard let day = program.nextDay,
              let index = days.firstIndex(where: { $0.persistentModelID == day.persistentModelID }) else {
            return nil
        }
        let exercises = day.orderedExercises.compactMap { planned -> TodayPlan.ExerciseSummary? in
            guard let exercise = planned.exercise else { return nil }
            return TodayPlan.ExerciseSummary(
                id: planned.persistentModelID,
                name: exercise.name,
                category: exercise.category,
                targetSets: planned.targetSets,
                repRange: planned.repRange,
                restRange: planned.restRange
            )
        }
        return TodayPlan(
            programName: program.name,
            dayName: day.name,
            dayNumber: index + 1,
            dayCount: days.count,
            muscleGroups: day.muscleGroups,
            exercises: exercises
        )
    }
}
