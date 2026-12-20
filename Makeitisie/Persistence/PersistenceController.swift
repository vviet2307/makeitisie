import Foundation
import OSLog
import SwiftData

/// Builds the app's `ModelContainer`.
///
/// The store lives in the App Group container from day one, so the widget
/// extension (and future extensions) can read it without a data migration.
/// Storage is strictly local: CloudKit is disabled explicitly.
enum PersistenceController {
    private static let storeFileName = "Makeitisie.store"
    private static let logger = Logger(subsystem: "Makeitisie", category: "Persistence")

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = try makeConfiguration(schema: schema, inMemory: inMemory)
        return try ModelContainer(
            for: schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: [configuration]
        )
    }

    private static func makeConfiguration(schema: Schema, inMemory: Bool) throws -> ModelConfiguration {
        if inMemory {
            return ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        guard let url = try sharedStoreURL() else {
            // Without the App Group entitlement the store falls back to the app's
            // private container. Fine for a quick run, but data written there is
            // invisible to the widget extension, so flag it loudly in debug.
            logger.fault("App Group \(AppGroup.identifier, privacy: .public) unavailable; using the default store location.")
            assertionFailure("App Group '\(AppGroup.identifier)' is not configured. See README → Xcode setup.")
            return ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    }

    private static func sharedStoreURL() throws -> URL? {
        guard let container = AppGroup.containerURL else { return nil }
        let directory = container.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: storeFileName, directoryHint: .notDirectory)
    }
}
