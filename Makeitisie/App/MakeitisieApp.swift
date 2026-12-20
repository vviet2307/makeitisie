import OSLog
import SwiftData
import SwiftUI

@main
struct MakeitisieApp: App {
    private let launch: AppLaunch

    init() {
        launch = AppLaunch.make()
    }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case let .ready(container, services, settings):
                RootView(settings: settings)
                    .environment(services)
                    .modelContainer(container)
            case let .failed(message):
                DataStoreErrorView(message: message)
            }
        }
    }
}

/// Result of opening the data store at launch. A store that cannot be opened
/// shows an error screen instead of crashing, and is never deleted
/// automatically, so no user data is lost.
@MainActor
enum AppLaunch {
    case ready(ModelContainer, AppServices, UserSettings)
    case failed(String)

    private static let logger = Logger(subsystem: "Makeitisie", category: "Launch")

    static func make() -> AppLaunch {
        do {
            let container = try PersistenceController.makeContainer()
            let services = AppServices(context: container.mainContext)
            do {
                try services.seedIfNeeded()
            } catch {
                // The app is usable without seed data (programs can be imported),
                // so a seeding failure is logged rather than fatal.
                logger.error("Seeding failed: \(error.localizedDescription, privacy: .public)")
            }
            let settings = try services.settings.current()
            // Before anything else can run: a Live Activity button may be what
            // launched the app, in the background.
            services.restTimer.start()
            services.proteinReminder.start()
            services.cardioCoordinator.start()
            return .ready(container, services, settings)
        } catch {
            logger.fault("Could not open the data store: \(error.localizedDescription, privacy: .public)")
            return .failed(error.localizedDescription)
        }
    }
}
