import Foundation
import Observation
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
    /// Live Activity, rest notification and Live Activity buttons. Inactive
    /// until `restTimer.start()`, which only the app launch calls.
    let restTimer: RestTimerCoordinator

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
        let workouts = WorkoutSessionService(
            context: context,
            sessions: WorkoutSessionRepository(context: context),
            attendance: AttendanceRepository(context: context, calendar: calendar),
            settings: settings,
            programEditing: programEditing,
            timer: WorkoutTimerStore(defaults: timerDefaults)
        )
        self.workouts = workouts
        self.restTimer = RestTimerCoordinator(
            workouts: workouts,
            settings: settings,
            liveActivity: RestLiveActivityController(),
            notifications: RestNotificationScheduler(settings: settings)
        )
    }

    func seedIfNeeded() throws {
        try SeedDataService(settings: settings, programs: programs, transfer: programTransfer).seedIfNeeded()
    }
}
