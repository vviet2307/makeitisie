import ActivityKit
import MakeitisieCore
import SwiftUI
import WidgetKit

/// A cardio session on the Lock Screen and in the Dynamic Island: the
/// elapsed time, and for intervals the current phase with its countdown.
///
/// Clocks are drawn from dates, so they tick without updates. The phase
/// only changes when the app updates it; once its end passes the content is
/// stale and the view falls back to the elapsed time.
struct CardioLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CardioActivityAttributes.self) { context in
            CardioLockScreenView(look: CardioActivityLook(state: context.state, isStale: context.isStale))
                .activityBackgroundTint(Color.black.opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let look = CardioActivityLook(state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(look.header, systemImage: look.symbol)
                        .font(.caption2.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(look.tint)
                        .lineLimit(1)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CardioClockText(look: look)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(look.tint)
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CardioDetailLine(look: look)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                }
            } compactLeading: {
                Image(systemName: look.symbol)
                    .foregroundStyle(look.tint)
            } compactTrailing: {
                CardioClockText(look: look)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(look.tint)
                    .frame(width: 52, alignment: .trailing)
            } minimal: {
                Image(systemName: look.symbol)
                    .foregroundStyle(look.tint)
            }
            .keylineTint(look.tint)
        }
    }
}

/// Labels and colours for the session's current state.
struct CardioActivityLook {
    let state: CardioActivityState
    let isStale: Bool

    /// Matches the app's accent colour (dark appearance, #FF4D4D), readable
    /// on the Live Activity's dark background.
    static var running: Color { Color(red: 1, green: 0.302, blue: 0.302) }
    static var work: Color { .orange }
    static var rest: Color { .green }

    /// The interval phase while it is still current.
    var phase: CardioActivityState.Phase? {
        guard let phase = state.phase, !isStale, phase.end > .now else { return nil }
        return phase
    }

    /// "Work · 3/8", or the session type.
    var header: String {
        phase?.title ?? state.typeName
    }

    var symbol: String { state.symbol }

    var tint: Color {
        switch phase?.kind {
        case .work: Self.work
        case .rest: Self.rest
        case nil: Self.running
        }
    }
}

/// Counts down the current phase, else up from the start.
struct CardioClockText: View {
    let look: CardioActivityLook

    var body: some View {
        Group {
            if let phase = look.phase {
                Text(timerInterval: phase.start...phase.end, countsDown: true)
            } else {
                Text(look.state.startedAt, style: .timer)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
    }
}

/// "Incline walk · 12:34 total" during a phase; the type alone otherwise.
struct CardioDetailLine: View {
    let look: CardioActivityLook

    var body: some View {
        Group {
            if look.phase != nil {
                Text("\(look.state.typeName) · \(Text(look.state.startedAt, style: .timer)) total")
            } else {
                Text(look.state.typeName)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

struct CardioLockScreenView: View {
    let look: CardioActivityLook

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: look.symbol)
                .font(.title)
                .foregroundStyle(look.tint)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(look.phase == nil ? "Cardio" : look.header)
                    .font(.caption2.weight(.bold))
                    .textCase(.uppercase)
                    .foregroundStyle(look.tint)
                CardioDetailLine(look: look)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 8)
            CardioClockText(look: look)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: 140, alignment: .trailing)
        }
        .padding(16)
    }
}
