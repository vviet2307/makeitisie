import MakeitisieCore
import SwiftData
import SwiftUI

/// Tab 2: attendance calendar and streaks, finished workouts, per-exercise
/// progress, body weight and cardio.
struct ProgressTabView: View {
    enum Route: Hashable {
        case workouts
        /// By id: the workout may be deleted while its screen is open.
        case workout(PersistentIdentifier)
        case exercise(Exercise)
        case bodyWeight
        case cardio
        case settings
    }

    private let services: AppServices
    @State private var viewModel: ProgressTabViewModel
    @State private var isLoggingWeight = false
    @Environment(\.scenePhase) private var scenePhase

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: ProgressTabViewModel(services: services))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        ProgressSectionHeader(title: "Attendance", systemImage: "calendar")
                        if let month = viewModel.month {
                            AttendanceCardView(
                                month: month,
                                streaks: viewModel.streaks,
                                week: viewModel.week,
                                canShowPreviousMonth: viewModel.canShowPreviousMonth,
                                canShowNextMonth: viewModel.canShowNextMonth,
                                onPreviousMonth: { withMotion(.snappy) { viewModel.showPreviousMonth() } },
                                onNextMonth: { withMotion(.snappy) { viewModel.showNextMonth() } },
                                onSelect: { day in viewModel.select(day) }
                            )
                        } else if let failure = viewModel.loadFailure {
                            LoadFailedView(title: "Couldn't load your progress", message: failure) {
                                viewModel.load()
                            }
                            .card()
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity, minHeight: 200)
                        }
                    }

                    RecentWorkoutsSection(workouts: viewModel.recentWorkouts, unit: viewModel.weightUnit)

                    TrainedExercisesSection(exercises: viewModel.exercises, unit: viewModel.weightUnit)

                    BodyWeightCard(trend: viewModel.bodyWeight, unit: viewModel.weightUnit) {
                        isLoggingWeight = true
                    }

                    CardioProgressCard(
                        thisWeek: viewModel.cardioWeeks.last,
                        averageMinutes: viewModel.cardioAverageMinutes,
                        targetMinutes: viewModel.cardioTargetMinutes
                    )
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.bottom, Theme.Spacing.xl)
            }
            .background(Theme.Palette.screenBackground)
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .workouts:
                    WorkoutHistoryView(services: services)
                case let .workout(id):
                    WorkoutDetailView(workoutID: id, services: services)
                case let .exercise(exercise):
                    ExerciseProgressView(exercise: exercise, services: services)
                case .bodyWeight:
                    BodyWeightView(services: services)
                case .cardio:
                    CardioProgressView(services: services)
                case .settings:
                    SettingsView(services: services)
                }
            }
            .confirmationDialog(
                dialogTitle,
                isPresented: $viewModel.marking.isPresented,
                titleVisibility: .visible,
                presenting: viewModel.marking.item
            ) { marking in
                ForEach(marking.marks, id: \.self) { mark in
                    Button(mark.title(onLoggedDay: marking.hasLoggedTraining), role: mark == .clear ? .destructive : nil) {
                        viewModel.apply(mark, to: marking)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { marking in
                if marking.hasLoggedTraining {
                    Text("This day has a logged workout, so it stays a gym day.")
                } else {
                    Text("Rest days never break your streak.")
                }
            }
            .sheet(isPresented: $isLoggingWeight) {
                LogWeightSheet(
                    source: services.bodyWeight,
                    unit: viewModel.weightUnit,
                    lastKilograms: viewModel.lastLoggedKilograms,
                    onSaved: { viewModel.bodyWeightDidChange() }
                )
            }
            .haptic(.success, trigger: viewModel.savedMarkCount)
            .errorAlert($viewModel.errorAlert)
            .onAppear { viewModel.load() }
            .onChange(of: scenePhase) { _, phase in
                // The day may have changed while the app was in the background.
                if phase == .active {
                    viewModel.load()
                }
            }
        }
    }

    private var dialogTitle: Text {
        guard let date = viewModel.marking.item?.date else { return Text("Mark day") }
        return Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
    }
}

/// The last finished workouts, and the way to all of them. Hidden until
/// there is one: the exercises section already says how to start.
private struct RecentWorkoutsSection: View {
    let workouts: [WorkoutRecord]
    let unit: WeightUnit

    var body: some View {
        if !workouts.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack {
                    ProgressSectionHeader(title: "Workouts", systemImage: "list.bullet")
                    NavigationLink("See all", value: ProgressTabView.Route.workouts)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                        .accessibilityLabel("See all workouts")
                }
                VStack(spacing: 0) {
                    ForEach(workouts) { workout in
                        NavigationLink(value: ProgressTabView.Route.workout(workout.id)) {
                            HStack(spacing: Theme.Spacing.s) {
                                WorkoutRow(workout: workout, unit: unit)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                            .frame(minHeight: Theme.Size.primaryTapTarget)
                        }
                        .buttonStyle(.plain)
                        if workout.id != workouts.last?.id {
                            Divider()
                        }
                    }
                }
                .card()
            }
        }
    }
}

/// Every trained exercise, most recent first, with its latest best.
private struct TrainedExercisesSection: View {
    let exercises: [TrainedExercise]
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            ProgressSectionHeader(title: "Exercises", systemImage: "dumbbell")
            if exercises.isEmpty {
                Text("Finish a workout to see strength charts and personal records here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(exercises) { item in
                        NavigationLink(value: ProgressTabView.Route.exercise(item.exercise)) {
                            TrainedExerciseRow(item: item, unit: unit)
                        }
                        .buttonStyle(.plain)
                        if item.id != exercises.last?.id {
                            Divider()
                        }
                    }
                }
                .card()
            }
        }
    }
}

private struct TrainedExerciseRow: View {
    let item: TrainedExercise
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.exercise.name)
                        .font(.body.weight(.semibold))
                        .multilineTextAlignment(.leading)
                    Text("Last trained \(item.latest.date.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: Theme.Spacing.xs)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(headline)
                        .font(.headline)
                        .monospacedDigit()
                    Text(item.latestEstimateKg == nil ? "Best set" : "e1RM")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: Theme.Size.primaryTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        guard let estimate = item.latestEstimateKg else {
            return "\(item.latestBestReps) reps"
        }
        return ProgressFormat.weight(estimate, unit: unit)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return ProgressTabView(services: preview.services)
        .environment(preview.services)
        .preferredColorScheme(.dark)
}
#endif
