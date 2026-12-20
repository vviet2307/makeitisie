#if DEBUG
import SwiftData
import SwiftUI

/// In-memory store with seed data for SwiftUI previews.
@MainActor
struct PreviewEnvironment {
    let container: ModelContainer
    let services: AppServices
    let settings: UserSettings

    static func make() -> PreviewEnvironment {
        do {
            let container = try PersistenceController.makeContainer(inMemory: true)
            let services = AppServices(context: container.mainContext)
            try services.seedIfNeeded()
            let settings = try services.settings.current()
            return PreviewEnvironment(container: container, services: services, settings: settings)
        } catch {
            fatalError("Preview store failed: \(error)")
        }
    }
}
#endif
