import SwiftUI
import UIKit

/// The app's haptic rulebook: every event of one kind feels the same,
/// wherever it happens. Views pick the event, never the raw feedback.
enum Haptic: CaseIterable {
    /// Something was logged, saved, started, activated or copied.
    case success
    /// A value or choice changed: a stepper step, another day, the turn.
    case selection
    /// Something was deleted, removed or discarded.
    case delete
    /// Worth a look, nothing failed: a short rest, a rest past its range.
    case warning
    /// An operation failed. Plays as the error alert appears.
    case error
    /// A timed cue to push: an interval's work phase begins.
    case strongCue
    /// A timed cue to ease off: a rest phase begins, a rest reaches its range.
    case softCue

    var feedback: SensoryFeedback {
        switch self {
        case .success: .success
        case .selection: .selection
        case .delete: .impact(weight: .medium)
        case .warning: .warning
        case .error: .error
        case .strongCue: .impact(weight: .heavy)
        case .softCue: .impact(weight: .light)
        }
    }

    /// Plays now, for actions that close their screen in the same tap,
    /// where a view-driven haptic would not get the chance to play.
    @MainActor
    func play() {
        switch self {
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .delete: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .strongCue: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .softCue: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    /// For `haptic(_:trigger:condition:)`: true when a flag turns on, so an
    /// alert or a notice plays once as it appears and not as it goes away.
    nonisolated static func turnedOn(_ old: Bool, _ new: Bool) -> Bool {
        !old && new
    }
}

extension View {
    /// Plays `haptic` whenever `trigger` changes.
    func haptic<Trigger: Equatable>(_ haptic: Haptic, trigger: Trigger) -> some View {
        sensoryFeedback(haptic.feedback, trigger: trigger)
    }

    /// Plays `haptic` when `trigger` changes and `condition(old, new)` holds.
    func haptic<Trigger: Equatable>(
        _ haptic: Haptic,
        trigger: Trigger,
        condition: @escaping @Sendable (Trigger, Trigger) -> Bool
    ) -> some View {
        sensoryFeedback(haptic.feedback, trigger: trigger, condition: condition)
    }

    /// Plays the haptic `choose(old, new)` returns, if any.
    func haptic<Trigger: Equatable>(
        trigger: Trigger,
        _ choose: @escaping @Sendable (Trigger, Trigger) -> Haptic?
    ) -> some View {
        sensoryFeedback(trigger: trigger) { old, new in
            choose(old, new)?.feedback
        }
    }
}
