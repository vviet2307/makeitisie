import Foundation
import SwiftData

/// A training partner for Duo mode. Partner sets never feed the user's
/// progression; when `keepsHistory` is on they are linked here so the partner
/// gets their own progress history.
@Model
final class Partner {
    var name: String = ""
    var keepsHistory: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \WorkoutSession.partner)
    var sessions: [WorkoutSession] = []

    @Relationship(deleteRule: .nullify, inverse: \LoggedSet.partner)
    var loggedSets: [LoggedSet] = []

    init(name: String, keepsHistory: Bool = false, createdAt: Date = .now) {
        self.name = name
        self.keepsHistory = keepsHistory
        self.createdAt = createdAt
    }
}
