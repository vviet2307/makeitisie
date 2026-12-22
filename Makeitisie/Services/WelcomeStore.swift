import Foundation

/// Remembers whether the first-run setup was done. Kept in `UserDefaults`,
/// like the other small dismissals, so the schema stays as it is.
@MainActor
final class WelcomeStore {
    private static let key = "welcome.isComplete"

    private let defaults: UserDefaults
    private let sessions: WorkoutSessionRepository
    private let cardio: CardioRepository

    init(defaults: UserDefaults, sessions: WorkoutSessionRepository, cardio: CardioRepository) {
        self.defaults = defaults
        self.sessions = sessions
        self.cardio = cardio
    }

    /// Only for someone new: anyone who already trained with the app, or is
    /// in the middle of a session, goes straight to it.
    var isNeeded: Bool {
        guard !defaults.bool(forKey: Self.key) else { return false }
        return !hasTrained
    }

    func complete() {
        defaults.set(true, forKey: Self.key)
    }

    /// Unreadable data counts as trained: the setup never gets in the way
    /// of the screens that can report the problem.
    private var hasTrained: Bool {
        do {
            return try sessions.activeSession() != nil
                || cardio.activeSession() != nil
                || !sessions.finishedSessions(limit: 1).isEmpty
                || !cardio.finishedSessions(limit: 1).isEmpty
        } catch {
            return true
        }
    }
}
