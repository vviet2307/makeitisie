import MakeitisieCore
import SwiftData
import SwiftUI

/// Progress → All workouts.
struct WorkoutHistoryView: View {
    @State private var viewModel: WorkoutHistoryViewModel

    init(services: AppServices) {
        _viewModel = State(initialValue: WorkoutHistoryViewModel(services: services))
    }

    var body: some View {
        content
            .navigationTitle("Workouts")
            .navigationBarTitleDisplayMode(.inline)
            .deleteWorkoutDialog($viewModel.deletion) { workout in
                withMotion { viewModel.delete(workout) }
            }
            .haptic(.delete, trigger: viewModel.deletedCount)
            .errorAlert($viewModel.errorAlert)
            .onAppear { viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        if let failure = viewModel.loadFailure {
            LoadFailedView(title: "Couldn't load your workouts", message: failure) { viewModel.load() }
        } else if viewModel.hasLoaded, viewModel.months.isEmpty {
            ContentUnavailableView(
                "No workouts yet",
                systemImage: "dumbbell",
                description: Text("Finished workouts show up here, where you can correct or delete them.")
            )
        } else {
            List(viewModel.months) { month in
                Section {
                    ForEach(month.workouts) { workout in
                        NavigationLink(value: ProgressTabView.Route.workout(workout.id)) {
                            WorkoutRow(workout: workout, unit: viewModel.weightUnit)
                        }
                        .swipeActions {
                            Button {
                                viewModel.deletion.present(workout)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                } header: {
                    Text(month.id, format: .dateTime.month(.wide).year())
                }
            }
        }
    }
}

/// "Upper A" over "Mon 3 Mar · 58:12", with sets and volume.
struct WorkoutRow: View {
    let workout: WorkoutRecord
    let unit: WeightUnit

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .font(.body.weight(.semibold))
                Text("\(workout.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) · \(DurationFormatting.clock(workout.duration))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Spacing.xs)
            VStack(alignment: .trailing, spacing: 2) {
                Text(workout.setCount == 1 ? "1 set" : "\(workout.setCount) sets")
                    .font(.headline)
                    .monospacedDigit()
                if workout.volumeKg > 0 {
                    Text(HistoryFormat.volume(workout.volumeKg, unit: unit))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: Theme.Size.minimumTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

enum HistoryFormat {
    /// "12,340 kg", rounded to whole units.
    static func volume(_ kilograms: Double, unit: WeightUnit) -> String {
        "\(unit.fromKilograms(kilograms).formatted(.number.precision(.fractionLength(0)))) \(unit.symbol)"
    }
}

extension View {
    /// "Delete workout?" with what goes along with it.
    func deleteWorkoutDialog(_ deletion: Binding<PresentedItem<WorkoutRecord>>, onDelete: @escaping (WorkoutRecord) -> Void) -> some View {
        confirmationDialog(
            "Delete workout?",
            isPresented: deletion.isPresented,
            titleVisibility: .visible,
            presenting: deletion.wrappedValue.item
        ) { workout in
            Button("Delete workout", role: .destructive) { onDelete(workout) }
            Button("Cancel", role: .cancel) {}
        } message: { workout in
            Text("\(workout.title), \(workout.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide))). Its sets leave your charts, records and progression too. This can't be undone.")
        }
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        WorkoutHistoryView(services: preview.services)
    }
    .preferredColorScheme(.dark)
}
#endif
