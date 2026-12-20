import Foundation
import MakeitisieCore
import OSLog
import Observation

/// Holds the workout timer phase (resting or in a set) and persists it, so
/// the rest countdown survives the app being suspended, killed or relaunched.
///
/// Stored in the App Group defaults rather than SwiftData: it is transient
/// UI state, not history. Rest actually taken is recorded on each set.
///
/// `onChange` lets `RestTimerCoordinator` mirror every change on the Lock
/// Screen and in the rest notification, whichever screen or Live Activity
/// button made it.
@MainActor
@Observable
final class WorkoutTimerStore {
    private static let storageKey = "workoutTimer.phase.v1"
    private static let logger = Logger(subsystem: "Makeitisie", category: "WorkoutTimer")

    private(set) var phase: WorkoutTimerPhase

    /// Called after each change with the previous and the new phase.
    @ObservationIgnored var onChange: (@MainActor (_ previous: WorkoutTimerPhase, _ current: WorkoutTimerPhase) -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        self.phase = Self.load(from: defaults)
    }

    func update(_ newPhase: WorkoutTimerPhase) {
        guard newPhase != phase else { return }
        let previous = phase
        phase = newPhase
        persist(newPhase)
        onChange?(previous, newPhase)
    }

    private func persist(_ phase: WorkoutTimerPhase) {
        guard phase != .idle else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(phase), forKey: Self.storageKey)
        } catch {
            // The in-memory timer keeps working; only relaunch restore is lost.
            Self.logger.error("Could not save the timer: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func load(from defaults: UserDefaults) -> WorkoutTimerPhase {
        guard let data = defaults.data(forKey: storageKey) else { return .idle }
        do {
            return try JSONDecoder().decode(WorkoutTimerPhase.self, from: data)
        } catch {
            logger.error("Discarding an unreadable saved timer: \(error.localizedDescription, privacy: .public)")
            defaults.removeObject(forKey: storageKey)
            return .idle
        }
    }
}
