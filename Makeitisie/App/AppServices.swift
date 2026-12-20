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

    init(context: ModelContext) {
        let settings = SettingsRepository(context: context)
        let programs = ProgramRepository(context: context)
        let exercises = ExerciseRepository(context: context)
        self.settings = settings
        self.programs = programs
        self.exercises = exercises
        self.programTransfer = ProgramTransferService(
            context: context,
            programs: programs,
            exercises: exercises,
            settings: settings
        )
    }

    func seedIfNeeded() throws {
        try SeedDataService(settings: settings, programs: programs, transfer: programTransfer).seedIfNeeded()
    }
}
