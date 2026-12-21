import MakeitisieCore
import SwiftUI

/// Pinned above the tab bar during a workout. While resting it counts down to
/// the target and then up, coloured by where the rest sits in the
/// exercise's range, with advice under it ("Rest is long, start your next
/// set"; in Duo mode "Wait 0:40 more" or a nudge for the partner). "Start
/// set" ends the rest and times the set. Reaching the target plays a haptic,
/// and the rest alert's sound when alerts are on.
struct RestTimerBar: View {
    let phase: WorkoutTimerPhase
    /// Duo mode's partner clock; `nil` when training alone.
    let partner: PartnerClock?
    let onStartSet: () -> Void
    let onExtend: () -> Void
    let onShorten: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        Group {
            switch phase {
            case .idle:
                EmptyView()
            case let .resting(rest):
                TimelineView(.periodic(from: rest.startedAt, by: 1)) { context in
                    RestCountdownView(
                        rest: rest,
                        partner: partner,
                        now: context.date,
                        onStartSet: onStartSet,
                        onExtend: onExtend,
                        onShorten: onShorten,
                        onDismiss: onDismiss
                    )
                }
            case let .inSet(set):
                SetInProgressView(set: set, onDismiss: onDismiss)
            }
        }
        .padding(Theme.Spacing.s)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }
}

private struct RestCountdownView: View {
    let rest: RestTimer
    let partner: PartnerClock?
    let now: Date
    let onStartSet: () -> Void
    let onExtend: () -> Void
    let onShorten: () -> Void
    let onDismiss: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let status: RestStatus = rest.status(at: now)
        let isPastTarget: Bool = rest.isPastTarget(at: now)
        VStack(spacing: Theme.Spacing.xs) {
            header(status: status, isPastTarget: isPastTarget)
            progressBar(status: status)
            controls
        }
        .modifier(RestHaptics(status: status, isPastTarget: isPastTarget))
    }

    private func header(status: RestStatus, isPastTarget: Bool) -> some View {
        AdaptiveStack(verticalAlignment: .center) {
            labels(status: status)
            Spacer(minLength: Theme.Spacing.xs)
            clock(status: status, isPastTarget: isPastTarget)
        }
        .accessibilityElement(children: .combine)
    }

    private func labels(status: RestStatus) -> some View {
        let advice = RestAdvice(rest: rest, partner: partner, at: now)
        return VStack(alignment: .leading, spacing: 2) {
            Text(status.timerLabel)
                .font(.caption.weight(.bold))
                .foregroundStyle(status.color)
                .textCase(.uppercase)
            Text("Next: \(rest.exerciseName)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .adaptiveLineLimit(1)
            adviceLine(advice)
        }
    }

    @ViewBuilder
    private func adviceLine(_ advice: RestAdvice) -> some View {
        if let message = advice.message, advice != .goodToGo {
            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(advice.color)
                .adaptiveLineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Range \(rest.range.formatted)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func clock(status: RestStatus, isPastTarget: Bool) -> some View {
        Text(rest.remaining(at: now).countdownClock)
            .font(.system(size: 40, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(status.color)
            .contentTransition(.numericText(countsDown: !isPastTarget))
    }

    private func progressBar(status: RestStatus) -> some View {
        let total: Double = Double(max(rest.targetSeconds, 1))
        let value: Double = min(rest.elapsed(at: now), Double(rest.targetSeconds))
        return ProgressView(value: value, total: total)
            .tint(status.color)
    }

    /// One row; at accessibility text sizes Start set gets its own row above
    /// the smaller actions.
    @ViewBuilder
    private var controls: some View {
        if Theme.Layout.isAccessibilityLayout(dynamicTypeSize) {
            VStack(spacing: Theme.Spacing.xs) {
                startSetButton
                HStack(spacing: Theme.Spacing.xs) {
                    shortenButton
                    extendButton
                    Spacer(minLength: 0)
                    closeButton
                }
            }
        } else {
            HStack(spacing: Theme.Spacing.xs) {
                shortenButton
                extendButton
                startSetButton
                closeButton
            }
        }
    }

    private var shortenButton: some View {
        Button("−15 s", action: onShorten)
            .buttonStyle(SecondaryButtonStyle(layout: .gym))
            .disabled(!rest.canShorten)
            .accessibilityLabel("Remove 15 seconds")
    }

    private var extendButton: some View {
        Button("+15 s", action: onExtend)
            .buttonStyle(SecondaryButtonStyle(layout: .gym))
            .disabled(!rest.canExtend)
            .accessibilityLabel("Add 15 seconds")
    }

    private var startSetButton: some View {
        Button(action: onStartSet) {
            Label("Start set", systemImage: "play.fill")
        }
        .buttonStyle(.primary)
    }

    private var closeButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
        }
        .buttonStyle(SecondaryButtonStyle(layout: .gym))
        .accessibilityLabel("Close timer")
    }
}

/// The rest timer's haptics: success when the target is reached, a soft cue
/// when the rest enters its range, and the gentle nudge when it passes the
/// range maximum.
private struct RestHaptics: ViewModifier {
    let status: RestStatus
    let isPastTarget: Bool

    func body(content: Content) -> some View {
        content
            .haptic(.success, trigger: isPastTarget, condition: Self.reachedTarget)
            .haptic(.softCue, trigger: status, condition: Self.enteredRange)
            .haptic(.warning, trigger: status, condition: Self.wentOver)
    }

    nonisolated private static func reachedTarget(_ wasPast: Bool, _ isPast: Bool) -> Bool {
        Haptic.turnedOn(wasPast, isPast)
    }

    nonisolated private static func enteredRange(_ previous: RestStatus, _ current: RestStatus) -> Bool {
        previous == .under && current == .inRange
    }

    nonisolated private static func wentOver(_ previous: RestStatus, _ current: RestStatus) -> Bool {
        previous == .inRange && current == .over
    }
}

private struct SetInProgressView: View {
    let set: SetTimer
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Set in progress")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .textCase(.uppercase)
                Text(set.exerciseName.map { "\($0): log it when you're done." } ?? "Log it when you're done.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .adaptiveLineLimit(1)
            }
            Spacer()
            Text(set.startedAt, style: .timer)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
            }
            .buttonStyle(SecondaryButtonStyle(layout: .gym))
            .accessibilityLabel("Close timer")
        }
    }
}

private extension RestAdvice {
    var color: Color {
        switch self {
        case .waitMore: Theme.Palette.restUnder
        case .restIsLong, .nudgePartner: Theme.Palette.restOver
        case .goodToGo: Theme.Palette.restInRange
        case .recovering, .partnerLifting: .secondary
        }
    }
}
