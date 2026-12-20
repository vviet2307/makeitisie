import Foundation

/// Who performed a logged set. Partner sets never feed the user's progression.
public enum Performer: String, CaseIterable, Codable, Sendable {
    case me
    case partner
}
