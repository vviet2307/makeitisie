import MakeitisieCore
import SwiftUI

/// Shown after "Finish workout". Closing it returns to the Workout tab, which
/// now shows the next day.
struct WorkoutSummaryView: View {
    let completed: CompletedWorkout
    let unit: WeightUnit

    @Environment(\.dismiss) private var dismiss

    private var summary: WorkoutSummary { completed.summary }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.Palette.completed)
                            .accessibilityHidden(true)
                        Text(completed.dayName.isEmpty ? "Workout done" : "\(completed.dayName) done")
                            .font(.title.bold())
                        if let next = completed.nextDayName {
                            Text("Next workout: \(next)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, Theme.Spacing.xs)
                }

                Section("Totals") {
                    LabeledContent("Duration", value: DurationFormatting.clock(summary.duration))
                    LabeledContent("Sets", value: "\(summary.completedSets)")
                    LabeledContent("Reps", value: "\(summary.totalReps)")
                    LabeledContent("Volume", value: volumeText)
                }

                Section("Exercises") {
                    ForEach(Array(summary.exercises.enumerated()), id: \.offset) { _, line in
                        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                            Text(line.name)
                                .font(.body.weight(.semibold))
                            Text(detail(for: line))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .navigationTitle("Workout complete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// "12,340 kg", with grouping, rounded to whole units.
    private var volumeText: String {
        let value = Int(unit.fromKilograms(summary.volumeKg).rounded())
        return "\(value.formatted()) \(unit.symbol)"
    }

    /// "3 sets · best 62.5 kg × 8"
    private func detail(for line: WorkoutSummary.ExerciseLine) -> String {
        let sets = line.completedSets == 1 ? "1 set" : "\(line.completedSets) sets"
        guard let best = line.bestSet else { return sets }
        return "\(sets) · best \(PerformedSetFormatter.string(for: best, unit: unit))"
    }
}
