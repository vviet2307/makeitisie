import SwiftUI
import UIKit

// Animation that respects Reduce Motion: with it on, changes still happen,
// just without the movement.

/// `withAnimation` that applies the change without animating when Reduce
/// Motion is on.
@MainActor
func withMotion<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : animation, body)
}

private struct MotionAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation?
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

private struct SlideTransition: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let edge: Edge

    func body(content: Content) -> some View {
        content.transition(reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity))
    }
}

extension View {
    /// `animation(_:value:)` that stays still when Reduce Motion is on.
    func motionAnimation<Value: Equatable>(_ animation: Animation?, value: Value) -> some View {
        modifier(MotionAnimation(animation: animation, value: value))
    }

    /// Slides in from `edge` while fading; only fades when Reduce Motion is on.
    func slideTransition(from edge: Edge) -> some View {
        modifier(SlideTransition(edge: edge))
    }
}
