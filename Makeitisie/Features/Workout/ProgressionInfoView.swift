import MakeitisieCore
import SwiftUI

/// The "Why?" sheet: how progression and rest suggestions work, in plain
/// language.
struct ProgressionInfoView: View {
    @Environment(\.dismiss) private var dismiss

    private struct LegendEntry: Identifiable {
        let action: ProgressionSuggestion.Action
        let meaning: String

        var id: ProgressionSuggestion.Action { action }
    }

    private static let legend = [
        LegendEntry(action: .increase, meaning: "Add weight next time"),
        LegendEntry(action: .hold, meaning: "Same weight, aim for more reps"),
        LegendEntry(action: .decrease, meaning: "Go lighter and build back up"),
        LegendEntry(action: .restLonger, meaning: "Rest longer before the next set"),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    ForEach(ProgressionGuide.sections) { section in
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text(section.title)
                                .font(.headline)
                            Text(section.body)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }

                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Text("The tags")
                            .font(.headline)
                        ForEach(Self.legend) { entry in
                            Label {
                                Text(entry.meaning)
                            } icon: {
                                Image(systemName: entry.action.symbolName)
                                    .foregroundStyle(entry.action.tint)
                            }
                        }
                    }
                }
                .padding(Theme.Spacing.m)
            }
            .navigationTitle(ProgressionGuide.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#if DEBUG
#Preview {
    ProgressionInfoView()
        .preferredColorScheme(.dark)
}
#endif
