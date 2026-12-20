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
    let partners: PartnerRepository
    let restSuggestions: RestSuggestionService
    let progression: ProgressionService
    /// Live Activity, rest notification and Live Activity buttons. Inactive
    /// until `restTimer.start()`, which only the app launch calls.
    let restTimer: RestTimerCoordinator

    /// - Parameter defaults: Where the workout timer, dismissed rest
    ///   suggestions and the dismissed deload banner persist; tests pass an
    ///   isolated suite.
    init(context: ModelContext, defaults: UserDefaults = AppGroup.userDefaults, calendar: Calendar = .current) {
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
        let sessions = WorkoutSessionRepository(context: context)
        let progression = ProgressionService(sessions: sessions, defaults: defaults)
        let workouts = WorkoutSessionService(
            context: context,
            sessions: sessions,
            attendance: AttendanceRepository(context: context, calendar: calendar),
            settings: settings,
            programEditing: programEditing,
            progression: progression,
            timer: WorkoutTimerStore(defaults: defaults)
        )
        self.progression = progression
        self.workouts = workouts
        self.partners = PartnerRepository(context: context)
        self.restSuggestions = RestSuggestionService(
            sessions: sessions,
            programEditing: programEditing,
            defaults: defaults
        )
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
