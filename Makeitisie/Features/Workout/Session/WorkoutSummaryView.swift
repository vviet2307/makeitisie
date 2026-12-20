import MakeitisieCore
import SwiftUI

/// Shown after "Finish workout". Closing it returns to the Workout tab, which
/// now shows the next day.
///
/// Besides the totals it shows how much of the rest landed in range, how
/// the Duo partner's sets lined up with it, and rest-target suggestions to
/// accept or dismiss.
struct WorkoutSummaryView: View {
    let completed: CompletedWorkout
    let unit: WeightUnit

    @Environment(\.dismiss) private var dismiss
    @Bindable private var suggestions: RestSuggestionsModel

    init(completed: CompletedWorkout, unit: WeightUnit) {
        self.completed = completed
        self.unit = unit
        _suggestions = Bindable(completed.restSuggestions)
    }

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
                    if let share = summary.restedInRange {
                        LabeledContent("Rested in range", value: "\(share.percent) % · \(share.inRange) of \(share.measured) sets")
                    }
                }

                if let partnerName = completed.partnerName, let sync = summary.duoSync {
                    Section {
                        LabeledContent("\(partnerName) finished early", value: timesText(sync.finishedEarly))
                        LabeledContent("\(partnerName) ran long", value: timesText(sync.ranLong))
                    } header: {
                        Text("Duo")
                    } footer: {
                        Text("Early: before your minimum rest, so you waited. Long: past your maximum rest. Measured over \(sync.measured) hand-overs.")
                    }
                }

                RestSuggestionsSection(model: suggestions)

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
            .errorAlert($suggestions.errorAlert)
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

    /// "Never", "Once", "3 times"
    private func timesText(_ count: Int) -> String {
        switch count {
        case 0: "Never"
        case 1: "Once"
        default: "\(count) times"
        }
    }

    /// "3 sets · best 62.5 kg × 8"
    private func detail(for line: WorkoutSummary.ExerciseLine) -> String {
        let sets = line.completedSets == 1 ? "1 set" : "\(line.completedSets) sets"
        guard let best = line.bestSet else { return sets }
        return "\(sets) · best \(PerformedSetFormatter.string(for: best, unit: unit))"
    }
}

/// "You usually rest 3:20 on Squat. Set target to 3:15?" with Accept and
/// Dismiss. Hidden when there is nothing to suggest.
private struct RestSuggestionsSection: View {
    let model: RestSuggestionsModel

    var body: some View {
        if !model.isEmpty {
            Section {
                ForEach(model.pending) { item in
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        Text(item.suggestion.message)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: Theme.Spacing.xs) {
                            Button {
                                withAnimation { model.accept(item) }
                            } label: {
                                Text(item.suggestion.acceptTitle)
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                withAnimation { model.dismiss(item) }
                            } label: {
                                Text("Dismiss")
                                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.vertical, Theme.Spacing.xxs)
                }
                ForEach(model.confirmations, id: \.self) { confirmation in
                    Label(confirmation, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Theme.Palette.completed)
                }
            } header: {
                Text("Rest targets")
            } footer: {
                Text("Based on the rests you actually took over your last sessions. Targets stay inside each exercise's range and only change when you accept.")
            }
        }
    }
}
