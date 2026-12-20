import MakeitisieCore
import SwiftUI

/// Pinned above the tab bar during a workout. While resting it counts down to
/// the target and then up, coloured by where the rest sits in the
/// exercise's range; "Start set" ends the rest and times the set. Reaching
/// the target plays a haptic, and the rest alert's sound when alerts are on.
struct RestTimerBar: View {
    let phase: WorkoutTimerPhase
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
    let now: Date
    let onStartSet: () -> Void
    let onExtend: () -> Void
    let onShorten: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        let status = rest.status(at: now)
        let isPastTarget = rest.isPastTarget(at: now)
        VStack(spacing: Theme.Spacing.xs) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(status.timerLabel)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(status.color)
                        .textCase(.uppercase)
                    Text("Next: \(rest.exerciseName)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text("Range \(rest.range.formatted)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Text(rest.remaining(at: now).countdownClock)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(status.color)
                    .contentTransition(.numericText(countsDown: !isPastTarget))
            }
            .accessibilityElement(children: .combine)

            ProgressView(value: min(rest.elapsed(at: now), Double(rest.targetSeconds)), total: Double(max(rest.targetSeconds, 1)))
                .tint(status.color)

            HStack(spacing: Theme.Spacing.xs) {
                Button(action: onShorten) {
                    Text("−15 s")
                        .frame(minWidth: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!rest.canShorten)
                .accessibilityLabel("Remove 15 seconds")

                Button(action: onExtend) {
                    Text("+15 s")
                        .frame(minWidth: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!rest.canExtend)
                .accessibilityLabel("Add 15 seconds")

                Button(action: onStartSet) {
                    Label("Start set", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Close timer")
            }
            .controlSize(.large)
        }
        .sensoryFeedback(.success, trigger: isPastTarget) { wasPast, isPast in !wasPast && isPast }
        .sensoryFeedback(.impact(weight: .light), trigger: status) { previous, current in
            previous == .under && current == .inRange
        }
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
                    .lineLimit(1)
            }
            Spacer()
            Text(set.startedAt, style: .timer)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel("Close timer")
        }
    }
}
