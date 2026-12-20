import Foundation
import MakeitisieCore
import OSLog
import Observation

/// Holds the workout timer (the user's rest or set and, in Duo mode, the
/// partner's set) and persists it, so it survives the app being suspended,
/// killed or relaunched.
///
/// Stored in the App Group defaults rather than SwiftData: it is transient
/// UI state, not history. Rest actually taken is recorded on each set.
///
/// `onChange` lets `RestTimerCoordinator` mirror every change on the Lock
/// Screen and in the rest notifications, whichever screen or Live Activity
/// button made it.
@MainActor
@Observable
final class WorkoutTimerStore {
    private static let storageKey = "workoutTimer.state.v2"
    /// Phases 2 and 3 stored only the user's phase.
    private static let legacyPhaseKey = "workoutTimer.phase.v1"
    private static let logger = Logger(subsystem: "Makeitisie", category: "WorkoutTimer")

    private(set) var state: WorkoutTimerState

    /// Called after each change with the previous and the new state.
    @ObservationIgnored var onChange: (@MainActor (_ previous: WorkoutTimerState, _ current: WorkoutTimerState) -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        self.state = Self.load(from: defaults)
    }

    /// The user's rest or set.
    var phase: WorkoutTimerPhase { state.phase }

    /// Duo mode's partner clock; `nil` when training alone.
    var partner: PartnerClock? { state.partner }

    /// Changes the user's rest or set, keeping Duo timing as it is.
    func update(_ newPhase: WorkoutTimerPhase) {
        update(state: state.with(phase: newPhase))
    }

    func update(state newState: WorkoutTimerState) {
        guard newState != state else { return }
        let previous = state
        state = newState
        persist(newState)
        onChange?(previous, newState)
    }

    /// No workout in progress: no rest, no set, no partner.
    func reset() {
        update(state: .idle)
    }

    private func persist(_ state: WorkoutTimerState) {
        guard state != .idle else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(state), forKey: Self.storageKey)
        } catch {
            // The in-memory timer keeps working; only relaunch restore is lost.
            Self.logger.error("Could not save the timer: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func load(from defaults: UserDefaults) -> WorkoutTimerState {
        guard let data = defaults.data(forKey: storageKey) else {
            return migrateLegacyPhase(in: defaults)
        }
        do {
            return try JSONDecoder().decode(WorkoutTimerState.self, from: data)
        } catch {
            logger.error("Discarding an unreadable saved timer: \(error.localizedDescription, privacy: .public)")
            defaults.removeObject(forKey: storageKey)
            return .idle
        }
    }

    /// Reads a timer saved by an earlier version once, then stores it in the
    /// current format.
    private static func migrateLegacyPhase(in defaults: UserDefaults) -> WorkoutTimerState {
        guard let data = defaults.data(forKey: legacyPhaseKey) else { return .idle }
        defaults.removeObject(forKey: legacyPhaseKey)
        do {
            let state = WorkoutTimerState(phase: try JSONDecoder().decode(WorkoutTimerPhase.self, from: data))
            defaults.set(try JSONEncoder().encode(state), forKey: storageKey)
            return state
        } catch {
            logger.error("Discarding an unreadable earlier timer: \(error.localizedDescription, privacy: .public)")
            return .idle
        }
    }
}
