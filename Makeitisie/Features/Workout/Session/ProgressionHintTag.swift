import MakeitisieCore
import SwiftUI

/// The progression hint on an exercise card ("⬆️ Increase to 62.5 kg").
/// Tapping it shows the one-line reason and a "Why?" link to the rules.
struct ProgressionHintTag: View {
    let hint: ProgressionHint
    let onWhy: () -> Void

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Button {
                withAnimation(.snappy) { isExpanded.toggle() }
            } label: {
                HStack(spacing: Theme.Spacing.xxs) {
                    Image(systemName: hint.action.symbolName)
                    Text(hint.title)
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                        .rotationEffect(isExpanded ? .degrees(180) : .zero)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(hint.action.tint)
                .padding(.horizontal, Theme.Spacing.s)
                .padding(.vertical, Theme.Spacing.xs)
                .background(
                    hint.action.tint.opacity(0.15),
                    in: RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                )
                .frame(minHeight: Theme.Size.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Suggestion: \(hint.title)")
            .accessibilityHint(isExpanded ? "Hides the reason." : "Shows the reason.")

            if isExpanded {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                    Text(hint.reason)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Why?", action: onWhy)
                        .font(.footnote.weight(.semibold))
                        .frame(minWidth: Theme.Size.minimumTapTarget, minHeight: Theme.Size.minimumTapTarget)
                        .accessibilityHint("Explains how suggestions work.")
                }
                .transition(.opacity)
            }
        }
    }
}

extension ProgressionSuggestion.Action {
    /// ⬆️ ➡️ ⬇️ ⏱️
    var symbolName: String {
        switch self {
        case .increase: "arrow.up"
        case .hold: "arrow.right"
        case .decrease: "arrow.down"
        case .restLonger: "timer"
        }
    }

    var tint: Color {
        switch self {
        case .increase: Theme.Palette.progressionIncrease
        case .hold: Theme.Palette.progressionHold
        case .decrease: Theme.Palette.progressionDecrease
        case .restLonger: Theme.Palette.restUnder
        }
    }
}

#if DEBUG
#Preview {
    VStack(alignment: .leading) {
        ProgressionHintTag(
            hint: ProgressionHint(action: .increase, title: "Increase to 62.5 kg", reason: "Every set reached 12 reps."),
            onWhy: {}
        )
        ProgressionHintTag(hint: .restLongerNow, onWhy: {})
    }
    .padding()
    .preferredColorScheme(.dark)
}
#endif
