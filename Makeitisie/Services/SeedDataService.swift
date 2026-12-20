import Foundation
import MakeitisieCore

/// Applies built-in data once per seed version.
///
/// The applied version is stored in `UserSettings`, so deleting the default
/// program never brings it back, and future seed additions (e.g. a new
/// template in version 2) apply exactly once.
@MainActor
struct SeedDataService {
    static let currentSeedVersion = 1

    let settings: SettingsRepository
    let programs: ProgramRepository
    let transfer: ProgramTransferService

    func seedIfNeeded() throws {
        let userSettings = try settings.current()
        guard userSettings.seedVersion < Self.currentSeedVersion else { return }

        // Recorded before importing so the import's single save persists both:
        // the program is never seeded twice, and never half-seeded.
        userSettings.seedVersion = Self.currentSeedVersion
        let hasActiveProgram = try programs.activeProgram() != nil
        try transfer.importProgram(DefaultProgram.document, makeActive: !hasActiveProgram)
    }
}
