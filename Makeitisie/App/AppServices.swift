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
    /// Attendance, trained exercises and their history for the Progress tab.
    let progress: ProgressService
    /// Weigh-ins; manual entry for now.
    let bodyWeight: any BodyWeightSource
    /// Food log, saved foods and targets.
    let nutrition: NutritionService
    /// The evening protein reminder. Inactive until `start()`, which only
    /// the app launch calls.
    let proteinReminder: ProteinReminderScheduler
    /// Cardio sessions, their history and calorie estimates.
    let cardio: CardioService
    /// The cardio Live Activity and interval cues. Inactive until `start()`,
    /// which only the app launch calls.
    let cardioCoordinator: CardioCoordinator
    /// Finished workouts: browse, correct, delete.
    let history: WorkoutHistoryService
    /// The backup file: everything stored, written or restored at once.
    let backup: BackupService
    /// Restores a backup with the data screens off the display.
    let restore: RestoreCoordinator
    /// "Gym day" reminders. Inactive until `start()`, which only the app
    /// launch calls.
    let gymReminder: GymReminderScheduler
    /// Whether the first-run setup is still to be shown.
    let welcome: WelcomeStore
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
        let sessions = WorkoutSessionRepository(context: context, calendar: calendar)
        let attendance = AttendanceRepository(context: context, calendar: calendar)
        let cardioSessions = CardioRepository(context: context, calendar: calendar)
        let progression = ProgressionService(sessions: sessions, defaults: defaults)
        let workouts = WorkoutSessionService(
            context: context,
            sessions: sessions,
            attendance: attendance,
            settings: settings,
            programEditing: programEditing,
            progression: progression,
            timer: WorkoutTimerStore(defaults: defaults),
            cardioSessions: cardioSessions
        )
        self.progression = progression
        self.workouts = workouts
        self.progress = ProgressService(sessions: sessions, attendance: attendance, settings: settings, calendar: calendar)
        let bodyWeight = BodyWeightRepository(context: context, calendar: calendar)
        self.bodyWeight = bodyWeight
        let nutrition = NutritionService(
            context: context,
            repository: NutritionRepository(context: context, calendar: calendar),
            settings: settings,
            bodyWeight: bodyWeight,
            cardio: cardioSessions,
            calendar: calendar
        )
        self.nutrition = nutrition
        self.proteinReminder = ProteinReminderScheduler(nutrition: nutrition, settings: settings, calendar: calendar)
        let cardio = CardioService(
            context: context,
            repository: cardioSessions,
            workouts: sessions,
            attendance: attendance,
            settings: settings,
            bodyWeight: bodyWeight,
            nutrition: nutrition,
            calendar: calendar
        )
        self.cardio = cardio
        self.cardioCoordinator = CardioCoordinator(cardio: cardio, settings: settings)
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
        self.history = WorkoutHistoryService(context: context, sessions: sessions, attendance: attendance)
        let backup = BackupService(context: context, settings: settings, sessions: sessions, cardio: cardioSessions, defaults: defaults)
        self.backup = backup
        self.restore = RestoreCoordinator(backup: backup)
        self.gymReminder = GymReminderScheduler(settings: settings, programs: programs, attendance: attendance, calendar: calendar)
        self.welcome = WelcomeStore(defaults: defaults, sessions: sessions, cardio: cardioSessions)
        restore.onRestored = { [weak self] in self?.dataWasRestored() }
    }

    /// Launch only: connects timers, Live Activities and reminders to iOS.
    func start() {
        restTimer.start()
        proteinReminder.start()
        cardioCoordinator.start()
        gymReminder.start()
    }

    /// Reminders carry facts that change with time and training; called as
    /// the app opens and closes.
    func refreshReminders() {
        proteinReminder.refresh()
        gymReminder.refresh()
    }

    private func dataWasRestored() {
        welcome.complete()
        restTimer.refresh()
        cardioCoordinator.refresh()
        refreshReminders()
        Task { await requestPermissionForRestoredReminders() }
    }

    /// Reminders that were on in the backup need this iPhone's permission.
    private func requestPermissionForRestoredReminders() async {
        guard let current = try? settings.current(),
              current.gymReminderEnabled || current.proteinReminderEnabled,
              await NotificationAuthorization.current() == .notDetermined else { return }
        _ = await proteinReminder.requestPermission()
        refreshReminders()
    }

    func seedIfNeeded() throws {
        try SeedDataService(settings: settings, programs: programs, transfer: programTransfer).seedIfNeeded()
    }
}
