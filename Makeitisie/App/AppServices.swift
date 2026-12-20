import Foundation
import SwiftData

/// Composition root: builds repositories and services once and hands them to
/// views through the SwiftUI environment. Views never touch `ModelContext`
/// directly.
@MainActor
@Observable
final class AppServices {
    let settings: SettingsRepository
    let programs: ProgramRepository
    let exercises: ExerciseRepository
    let programTransfer: ProgramTransferService
    let programEditing: ProgramEditingService
    let workouts: WorkoutSessionService

    /// - Parameter timerDefaults: Where the workout timer persists; tests pass
    ///   an isolated suite.
    init(context: ModelContext, timerDefaults: UserDefaults = AppGroup.userDefaults, calendar: Calendar = .current) {
        let settings = SettingsRepository(context: context)
        let programs = ProgramRepository(context: context)
        let exercises = ExerciseRepository(context: context)
        let programEditing = ProgramEditingService(context: context, settings: settings)
        self.settings = settings
        self.programs = programs
        self.exercises = exercises
        self.programEditing = programEditing
        self.programTransfer = ProgramTransferService(
            context: context,
            programs: programs,
            exercises: exercises,
            settings: settings
        )
        self.workouts = WorkoutSessionService(
            context: context,
            sessions: WorkoutSessionRepository(context: context),
            attendance: AttendanceRepository(context: context, calendar: calendar),
            settings: settings,
            programEditing: programEditing,
            timer: WorkoutTimerStore(defaults: timerDefaults)
        )
    }

    func seedIfNeeded() throws {
        try SeedDataService(settings: settings, programs: programs, transfer: programTransfer).seedIfNeeded()
    }
}
