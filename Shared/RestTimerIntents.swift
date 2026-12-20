import AppIntents
import OSLog

/// What a Live Activity button asks the workout timer to do.
enum RestTimerAction: Sendable {
    case skipRest
    case extendRest
}

/// Hands Live Activity button taps to the app's workout timer.
///
/// The intents below are compiled into the widget extension, which only uses
/// them to build the buttons, and into the app. The system always performs a
/// `LiveActivityIntent` in the app's process, launching the app in the
/// background if needed, and the app installs `handler` at launch, before any
/// intent can run.
@MainActor
enum RestTimerActionRouter {
    static var handler: (@MainActor (RestTimerAction) async -> Void)?

    private static let logger = Logger(subsystem: "Makeitisie", category: "LiveActivity")

    static func perform(_ action: RestTimerAction) async {
        guard let handler else {
            // Only when the data store failed to open: there is no workout to act on.
            logger.error("Ignoring a Live Activity button: the workout timer is not running.")
            return
        }
        await handler(action)
    }
}

/// "Skip rest" / "Start set": ends the rest and times the next set.
struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"

    func perform() async throws -> some IntentResult {
        await RestTimerActionRouter.perform(.skipRest)
        return .result()
    }
}

/// "+15 s": adds 15 seconds to the rest countdown.
struct ExtendRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 15 seconds to rest"

    func perform() async throws -> some IntentResult {
        await RestTimerActionRouter.perform(.extendRest)
        return .result()
    }
}
