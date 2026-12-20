import MakeitisieCore
import SwiftUI

/// Duo mode: whose turn it is ("You" / "Alex", with the partner's set clock)
/// and one big button to hand the turn over. Logging a set swaps turns on
/// its own; the button is for everything else (the partner goes first, or
/// skips a set).
struct DuoTurnBar: View {
    let partnerName: String
    let partner: PartnerClock?
    let onSwap: () -> Void

    private var isPartnerTurn: Bool { partner?.isLifting == true }

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Turn")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                    Text(isPartnerTurn ? partnerName : "You")
                        .font(.title2.bold())
                        .foregroundStyle(isPartnerTurn ? Theme.Palette.partner : Color.primary)
                        .lineLimit(1)
                    if isPartnerTurn, let startedAt = partner?.setStartedAt {
                        Text(startedAt, style: .timer)
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(isPartnerTurn ? "\(partnerName)'s turn" : "Your turn")

            Spacer(minLength: Theme.Spacing.xs)

            Button(action: onSwap) {
                Label(isPartnerTurn ? "Swap to you" : "Swap to \(partnerName)", systemImage: "arrow.left.arrow.right")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(minWidth: 150, minHeight: Theme.Size.primaryTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .tint(isPartnerTurn ? Color.accentColor : Theme.Palette.partner)
            .accessibilityHint("Hands the turn over without logging a set")
        }
        .padding(Theme.Spacing.s)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        .sensoryFeedback(.selection, trigger: isPartnerTurn)
    }
}

/// "Short rest, expect fewer reps": shown for a moment when a compound set
/// starts before the range minimum. Never blocks the set.
struct ShortRestToast: View {
    var body: some View {
        Label(RestTimer.shortRestMessage, systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .background(Theme.Palette.restUnder.opacity(0.9), in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
            .accessibilityAddTraits(.isStaticText)
    }
}
