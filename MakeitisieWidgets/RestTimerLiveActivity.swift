import ActivityKit
import AppIntents
import MakeitisieCore
import SwiftUI
import WidgetKit

/// The rest timer on the Lock Screen and in the Dynamic Island. In Duo mode
/// it also says whose turn it is: "Alex's set · 0:42" while the partner
/// lifts, "Your rest · 1:15 / 2:00" once it is the user's turn.
///
/// Every clock is drawn from dates with `Text(timerInterval:)`,
/// `Text(_:style: .timer)` and `ProgressView(timerInterval:)`, so iOS keeps it
/// ticking without updates from the app. When the rest target passes, the
/// content goes stale and iOS redraws it in its "rest over" look.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestActivityAttributes.self) { context in
            RestLockScreenView(look: context.look)
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestHeaderLabel(look: context.look)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestClockText(look: context.look)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(context.look.tint)
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    RestSetInfo(state: context.state, alignment: .center)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    RestControls(look: context.look)
                }
            } compactLeading: {
                Image(systemName: context.look.symbol)
                    .foregroundStyle(context.look.tint)
            } compactTrailing: {
                RestClockText(look: context.look)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(context.look.tint)
                    .frame(width: 52, alignment: .trailing)
            } minimal: {
                RestClockText(look: context.look)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(context.look.tint)
                    .minimumScaleFactor(0.6)
            }
            .keylineTint(context.look.tint)
        }
    }
}

private extension ActivityViewContext where Attributes == RestActivityAttributes {
    var look: RestTimerLook {
        RestTimerLook(state: state, isStale: isStale)
    }
}

/// Labels, colours and symbols for each state of the timer.
struct RestTimerLook {
    let state: RestActivityState
    /// True once iOS has marked the content stale, i.e. the rest target passed.
    let isStale: Bool

    /// Matches the app's accent colour (dark appearance, #FF4D4D), readable
    /// on the Live Activity's dark background.
    static var running: Color { Color(red: 1, green: 0.302, blue: 0.302) }
    /// Matches the app's "good to go" rest colour.
    static var ready: Color { .green }

    var isResting: Bool { state.mode == .resting }

    /// Rest target reached. `isStale` flips at the target; the date check
    /// covers any redraw iOS makes later for other reasons.
    var isRestOver: Bool {
        isResting && (isStale || state.isPastTarget(at: .now))
    }

    var header: String {
        switch state.mode {
        case .resting: state.turnTitle ?? (isRestOver ? "Rest over" : "Rest")
        case .inSet: "Set in progress"
        }
    }

    /// Pause for a rest, dumbbell for a set, two people while the partner
    /// lifts.
    var symbol: String {
        switch state.mode {
        case .resting: state.turn == .partner ? "person.2.fill" : "pause.fill"
        case .inSet: "dumbbell.fill"
        }
    }

    var tint: Color {
        isRestOver ? Self.ready : Self.running
    }

    var skipTitle: String {
        isRestOver ? "Start set" : "Skip rest"
    }
}

/// Counts down to the rest target, then up past it ("+0:12"); counts up
/// during a set.
struct RestClockText: View {
    let look: RestTimerLook

    var body: some View {
        Group {
            if look.isRestOver {
                Text("+\(Text(look.state.countdown.upperBound, style: .timer))")
            } else if look.isResting {
                Text(timerInterval: look.state.countdown, countsDown: true)
            } else {
                Text(look.state.startedAt, style: .timer)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
    }
}

struct RestHeaderLabel: View {
    let look: RestTimerLook

    var body: some View {
        Label(look.header, systemImage: look.symbol)
            .font(.caption2.weight(.bold))
            .textCase(.uppercase)
            .foregroundStyle(look.tint)
            .lineLimit(1)
    }
}

/// Exercise name and "Set 2 of 3 · 80 kg × 8"; in a Duo rest, the turn
/// line instead of the set.
struct RestSetInfo: View {
    let state: RestActivityState
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(state.exerciseName ?? "Next set")
                .font(.headline)
                .foregroundStyle(.white)
                // "Barbell Bench Press" beside the big clock: shrink, don't cut.
                .minimumScaleFactor(0.75)
            Group {
                if state.isDuo, state.mode == .resting {
                    DuoTurnLine(state: state)
                } else if let setDescription = state.setDescription {
                    Text(setDescription)
                }
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.7))
            .monospacedDigit()
        }
        .lineLimit(1)
    }
}

/// "Alex's set · 0:42" while the partner lifts, else "Your rest · 1:15 /
/// 2:00". Both clocks count up on their own.
struct DuoTurnLine: View {
    let state: RestActivityState

    var body: some View {
        if let title = state.partnerSetTitle, let partnerStart = state.partnerSetStartedAt {
            Text("\(title) · \(Text(partnerStart, style: .timer))")
        } else {
            Text("Your rest · \(Text(state.startedAt, style: .timer)) / \(state.targetClock)")
        }
    }
}

/// Rest progress across the exercise's range: the bar fills from the rest
/// start, the green strip under it is the "good to go" zone and the white
/// tick is the countdown target.
struct RestRangeBarView: View {
    let state: RestActivityState
    let bar: RestRangeBar
    let tint: Color

    var body: some View {
        VStack(spacing: 4) {
            ProgressView(timerInterval: state.startedAt...bar.end, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(tint)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(RestTimerLook.ready)
                        .frame(width: max(0, proxy.size.width * (bar.greenEnd - bar.greenStart)), height: 3)
                        .offset(x: proxy.size.width * bar.greenStart)
                    Rectangle()
                        .fill(.white)
                        .frame(width: 2, height: 7)
                        .offset(x: min(proxy.size.width - 2, proxy.size.width * bar.target))
                }
                .frame(height: 7)
            }
            .frame(height: 7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest range \(state.range?.formatted ?? "")")
    }
}

/// Rest progress and the "+15 s" / "Skip rest" buttons. Empty during a set.
struct RestControls: View {
    let look: RestTimerLook

    var body: some View {
        if look.isResting {
            VStack(spacing: 8) {
                if let bar = look.state.rangeBar {
                    RestRangeBarView(state: look.state, bar: bar, tint: look.tint)
                }
                HStack(spacing: 8) {
                    if look.state.canExtend {
                        Button(intent: ExtendRestIntent()) {
                            Text("+15 s")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 88, height: 44)
                                .background(.white.opacity(0.18), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add 15 seconds")
                    }
                    Button(intent: SkipRestIntent()) {
                        Label(look.skipTitle, systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(look.tint, in: Capsule())
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct RestLockScreenView: View {
    let look: RestTimerLook

    // iOS gives the Lock Screen presentation at most 160 pt of height.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    RestHeaderLabel(look: look)
                    RestSetInfo(state: look.state, alignment: .leading)
                }
                Spacer(minLength: 0)
                RestClockText(look: look)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(look.tint)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: 136, alignment: .trailing)
            }
            RestControls(look: look)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

#if DEBUG
private extension RestActivityState {
    static var previewResting: RestActivityState {
        RestActivityState(
            mode: .resting,
            startedAt: .now.addingTimeInterval(-30),
            targetEnd: .now.addingTimeInterval(150),
            exerciseName: "Barbell Bench Press",
            setDescription: "Set 2 of 3 · 80 kg × 8",
            canExtend: true,
            range: RestRange(min: 120, target: 180, max: 240)
        )
    }

    static var previewRestOver: RestActivityState {
        RestActivityState(
            mode: .resting,
            startedAt: .now.addingTimeInterval(-200),
            targetEnd: .now.addingTimeInterval(-20),
            exerciseName: "Barbell Bench Press",
            setDescription: "Set 2 of 3 · 80 kg × 8",
            canExtend: true,
            range: RestRange(min: 120, target: 180, max: 240)
        )
    }

    static var previewDuoPartnerLifting: RestActivityState {
        RestActivityState(
            mode: .resting,
            startedAt: .now.addingTimeInterval(-42),
            targetEnd: .now.addingTimeInterval(78),
            exerciseName: "Barbell Squat",
            setDescription: "Set 3 of 4 · 100 kg × 5",
            canExtend: true,
            range: RestRange(min: 120, target: 120, max: 180),
            partnerName: "Alex",
            partnerSetStartedAt: .now.addingTimeInterval(-42)
        )
    }

    static var previewDuoMyTurn: RestActivityState {
        RestActivityState(
            mode: .resting,
            startedAt: .now.addingTimeInterval(-75),
            targetEnd: .now.addingTimeInterval(45),
            exerciseName: "Barbell Squat",
            setDescription: "Set 3 of 4 · 100 kg × 5",
            canExtend: true,
            range: RestRange(min: 90, target: 120, max: 180),
            partnerName: "Alex",
            partnerSetStartedAt: nil
        )
    }

    static var previewInSet: RestActivityState {
        RestActivityState(
            mode: .inSet,
            startedAt: .now.addingTimeInterval(-25),
            targetEnd: .now.addingTimeInterval(-25),
            exerciseName: "Barbell Bench Press",
            setDescription: "Set 2 of 3 · 80 kg × 8",
            canExtend: false,
            range: nil
        )
    }
}

#Preview("Lock Screen", as: .content, using: RestActivityAttributes()) {
    RestTimerLiveActivity()
} contentStates: {
    RestActivityState.previewResting
    RestActivityState.previewRestOver
    RestActivityState.previewInSet
    RestActivityState.previewDuoPartnerLifting
    RestActivityState.previewDuoMyTurn
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: RestActivityAttributes()) {
    RestTimerLiveActivity()
} contentStates: {
    RestActivityState.previewResting
    RestActivityState.previewInSet
    RestActivityState.previewDuoPartnerLifting
}

#Preview("Compact", as: .dynamicIsland(.compact), using: RestActivityAttributes()) {
    RestTimerLiveActivity()
} contentStates: {
    RestActivityState.previewResting
    RestActivityState.previewRestOver
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: RestActivityAttributes()) {
    RestTimerLiveActivity()
} contentStates: {
    RestActivityState.previewResting
}
#endif
