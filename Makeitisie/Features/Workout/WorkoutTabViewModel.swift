import Foundation
import MakeitisieCore
import Observation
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

    let program: Program
    let day: ProgramDay
    /// The program's other days, for "Train another day".
    let otherDays: [ProgramDay]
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

/// The unfinished workout, shown with a Resume button.
struct WorkoutInProgress: Equatable {
    let dayName: String
    let startedAt: Date
    let completedSets: Int
    let totalSets: Int
}

@MainActor
@Observable
final class WorkoutTabViewModel {
    enum LiftState: Equatable {
        case loading
        case noActiveProgram
        case emptyProgram(name: String)
        case inProgress(WorkoutInProgress)
        case ready(TodayPlan)
        case failed(String)
    }

    private(set) var liftState: LiftState = .loading
    /// Strength has dipped on most lifts: suggest a deload week.
    private(set) var isDeloadWeekDue = false
    var errorAlert = ErrorAlert()

    /// Set once per launch when an interrupted workout is found, so the app
    /// reopens it instead of showing the overview.
    private var hasCheckedForRestore = false
    private var shouldOpenRestoredWorkout = false

    private let programs: ProgramRepository
    private let workouts: WorkoutSessionService
    private let progression: ProgressionService

    init(services: AppServices) {
        self.programs = services.programs
        self.workouts = services.workouts
        self.progression = services.progression
    }

    func load() {
        do {
            if let session = try workouts.activeSession() {
                liftState = .inProgress(Self.makeInProgress(from: session))
                if !hasCheckedForRestore {
                    shouldOpenRestoredWorkout = true
                }
                hasCheckedForRestore = true
                return
            }
            hasCheckedForRestore = true

            guard let program = try programs.activeProgram() else {
                liftState = .noActiveProgram
                return
            }
            guard let plan = Self.makePlan(for: program) else {
                liftState = .emptyProgram(name: program.name)
                return
            }
            liftState = .ready(plan)
            isDeloadWeekDue = progression.isDeloadWeekDue()
        } catch {
            liftState = .failed(error.localizedDescription)
        }
    }

    /// Hides the deload banner until another workout is finished.
    func dismissDeloadWeek() {
        do {
            try progression.dismissDeloadWeek()
            isDeloadWeekDue = false
        } catch {
            errorAlert.show(error)
        }
    }

    /// `true` once after launch when an interrupted workout should be reopened.
    func consumeRestoreRequest() -> Bool {
        defer { shouldOpenRestoredWorkout = false }
        return shouldOpenRestoredWorkout
    }

    /// - Returns: `true` when the workout was created and should be opened.
    func startWorkout(_ day: ProgramDay) -> Bool {
        do {
            try workouts.start(day: day)
            load()
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    private static func makeInProgress(from session: WorkoutSession) -> WorkoutInProgress {
        let sets = session.sets.filter { $0.performedBy == .me }
        return WorkoutInProgress(
            dayName: session.programDayName.isEmpty ? "Workout" : session.programDayName,
            startedAt: session.startedAt ?? session.date,
            completedSets: sets.filter(\.isCompleted).count,
            totalSets: sets.count
        )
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
            program: program,
            day: day,
            otherDays: days.filter { $0.persistentModelID != day.persistentModelID },
            programName: program.name,
            dayName: day.name,
            dayNumber: index + 1,
            dayCount: days.count,
            muscleGroups: day.muscleGroups,
            exercises: exercises
        )
    }
}
