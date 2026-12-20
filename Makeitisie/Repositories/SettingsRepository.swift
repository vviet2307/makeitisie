import Foundation
import SwiftData

/// Owns the single `UserSettings` record.
@MainActor
final class SettingsRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// The settings record, created on first access.
    func current() throws -> UserSettings {
        var descriptor = FetchDescriptor<UserSettings>(sortBy: [SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let settings = UserSettings()
        context.insert(settings)
        try context.save()
        return settings
    }

    /// Persists changes made to the settings record.
    func save() throws {
        guard context.hasChanges else { return }
        try context.save()
    }
}
