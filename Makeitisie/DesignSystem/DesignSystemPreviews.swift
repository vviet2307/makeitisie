#if DEBUG
import SwiftUI

/// The shared components in one place, to check contrast in both modes and
/// the accessibility layout at the largest text size.
private struct DesignSystemCatalog: View {
    @State private var reps = 8

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ValueStepper(
                    title: "Reps",
                    valueText: "\(reps)",
                    caption: "Target 8–12",
                    canDecrement: reps > 1,
                    canIncrement: reps < 50,
                    onDecrement: { reps -= 1 },
                    onIncrement: { reps += 1 }
                )
                .card()

                VStack(spacing: Theme.Spacing.s) {
                    Button("Log set") {}
                        .buttonStyle(.primary)
                    Button("Swap to Alex") {}
                        .buttonStyle(.primary(fill: Theme.Palette.partner))
                    HStack(spacing: Theme.Spacing.xs) {
                        Button("−15 s") {}
                            .buttonStyle(SecondaryButtonStyle(layout: .gym))
                        Button("Start set") {}
                            .buttonStyle(.primary)
                    }
                    Button("Try again") {}
                        .buttonStyle(.compactPrimary)
                }

                AdaptiveGrid(columns: 3) {
                    TagView(text: "In range", systemImage: "checkmark", tint: Theme.Palette.restInRange)
                    TagView(text: "Long rest", systemImage: "timer", tint: Theme.Palette.restOver)
                    TagView(text: "Recovering", systemImage: "timer", tint: Theme.Palette.restUnder)
                    TagView(text: "Increase", systemImage: "arrow.up", tint: Theme.Palette.progressionIncrease)
                    TagView(text: "Hold", systemImage: "arrow.right", tint: Theme.Palette.progressionHold)
                    TagView(text: "PR", systemImage: "trophy.fill", tint: Theme.Palette.personalRecord)
                    TagView(text: "Partner", systemImage: "person.2", tint: Theme.Palette.partner)
                    TagView(text: "Swapped", systemImage: "arrow.left.arrow.right", tint: Theme.Palette.sessionChange)
                    TagView(text: "Active", systemImage: "checkmark", tint: .accentColor)
                }
                .card()

                VStack(spacing: 0) {
                    EmptyRowText("Nothing logged today yet. Tap Add food or a saved food.")
                }
                .card()

                LoadFailedView(title: "Couldn't load cardio", message: "The data couldn't be read.") {}
                    .card()
            }
            .padding(Theme.Spacing.m)
        }
        .background(Theme.Palette.screenBackground)
    }
}

#Preview("Dark") {
    DesignSystemCatalog()
        .preferredColorScheme(.dark)
}

#Preview("Light") {
    DesignSystemCatalog()
        .preferredColorScheme(.light)
}

#Preview("Largest text") {
    DesignSystemCatalog()
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
#endif
