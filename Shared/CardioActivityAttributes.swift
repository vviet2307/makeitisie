import ActivityKit
import MakeitisieCore

/// The cardio session Live Activity. Everything it shows lives in the
/// content state, `CardioActivityState`.
struct CardioActivityAttributes: ActivityAttributes {
    typealias ContentState = CardioActivityState
}
