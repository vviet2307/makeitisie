import ActivityKit
import MakeitisieCore

/// The rest timer Live Activity. Everything it shows changes with the timer,
/// so it has no fixed attributes; the content state is `RestActivityState`.
struct RestActivityAttributes: ActivityAttributes {
    typealias ContentState = RestActivityState
}
