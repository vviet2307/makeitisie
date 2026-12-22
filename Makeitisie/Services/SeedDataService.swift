import Foundation
import MakeitisieCore

/// Applies built-in data once per seed version.
///
/// The applied version is stored in `UserSettings`, so deleting the default
/// program never brings it back, and each seed addition applies exactly once,
/// on new and existing installs alike.
@MainActor
struct SeedDataService {
    /// The program each seed version adds, in order. Only ever append.
    private static let additions: [(version: Int, document: ProgramDocument)] = [
        (1, DefaultProgram.document),
        (2, Vi01Program.document),
    ]

    static let currentSeedVersion = 2

    let settings: SettingsRepository
    let programs: ProgramRepository
    let transfer: ProgramTransferService

    func seedIfNeeded() throws {
        let userSettings = try settings.current()
        for addition in Self.additions where addition.version > userSettings.seedVersion {
            // Recorded before importing so the import's single save persists both:
            // the program is never seeded twice, and never half-seeded.
            userSettings.seedVersion = addition.version
            // An update never switches the program someone is training.
            let hasActiveProgram = try programs.activeProgram() != nil
            try transfer.importProgram(addition.document, makeActive: !hasActiveProgram)
        }
    }
}
