import MakeitisieCore
import SwiftUI

/// Tab 1. Lift and Cardio share one screen, switched by a segmented control.
struct WorkoutTabView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case lift = "Lift"
        case cardio = "Cardio"

        var id: Self { self }
    }

    enum Route: Hashable {
        case programs
        case settings
        case activeWorkout
    }

    private let services: AppServices
    @State private var viewModel: WorkoutTabViewModel
    @State private var mode: Mode = .lift
    @State private var path = NavigationPath()
    @State private var isShowingProgressionInfo = false

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: WorkoutTabViewModel(services: services))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)

                    switch mode {
                    case .lift:
                        LiftOverviewView(
                            state: viewModel.liftState,
                            isDeloadWeekDue: viewModel.isDeloadWeekDue,
                            onStart: { day in
                                if viewModel.startWorkout(day) {
                                    path.append(Route.activeWorkout)
                                }
                            },
                            onWhy: { isShowingProgressionInfo = true },
                            onDismissDeload: { withAnimation { viewModel.dismissDeloadWeek() } }
                        )
                    case .cardio:
                        CardioOverviewView()
                    }
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.bottom, Theme.Spacing.xl)
            }
            .background(Theme.Palette.screenBackground)
            .navigationTitle("Workout")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: Route.programs) {
                        Label("Programs", systemImage: "list.bullet.rectangle.portrait")
                    }
                    NavigationLink(value: Route.settings) {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .programs:
                    ProgramListView(services: services)
                case .settings:
                    SettingsView(services: services)
                case .activeWorkout:
                    ActiveWorkoutView(services: services)
                }
            }
            .navigationDestination(for: ProgramEditorDestination.self) { destination in
                ProgramEditorView(program: destination.program, services: services)
            }
            .errorAlert($viewModel.errorAlert)
            .sheet(isPresented: $isShowingProgressionInfo) {
                ProgressionInfoView()
            }
            .onAppear {
                viewModel.load()
                if viewModel.consumeRestoreRequest() {
                    path.append(Route.activeWorkout)
                }
            }
        }
    }
}

/// Lift mode: the next program day with Start, or the workout in progress.
private struct LiftOverviewView: View {
    let state: WorkoutTabViewModel.LiftState
    let isDeloadWeekDue: Bool
    let onStart: (ProgramDay) -> Void
    let onWhy: () -> Void
    let onDismissDeload: () -> Void

    var body: some View {
        switch state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        case .noActiveProgram:
            ContentUnavailableView {
                Label("No active program", systemImage: "list.bullet.rectangle.portrait")
            } description: {
                Text("Pick or import a program to see today's workout.")
            } actions: {
                NavigationLink("Choose a program", value: WorkoutTabView.Route.programs)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        case let .emptyProgram(name):
            ContentUnavailableView(
                "\(name) has no days",
                systemImage: "calendar.badge.exclamationmark",
                description: Text("Add days to the program or choose another one.")
            )
        case let .failed(message):
            ContentUnavailableView(
                "Couldn't load today's workout",
                systemImage: "exclamationmark.triangle",
                description: Text(message)
            )
        case let .inProgress(workout):
            WorkoutInProgressCard(workout: workout)
        case let .ready(plan):
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                TodayHeaderView(plan: plan)

                if isDeloadWeekDue {
                    DeloadWeekBanner(onWhy: onWhy, onDismiss: onDismissDeload)
                }

                Button {
                    onStart(plan.day)
                } label: {
                    Label("Start workout", systemImage: "play.fill")
                }
                .buttonStyle(.primary)
                .disabled(plan.exercises.isEmpty)

                HStack {
                    if !plan.otherDays.isEmpty {
                        Menu {
                            ForEach(plan.otherDays) { day in
                                Button(day.name) { onStart(day) }
                            }
                        } label: {
                            Label("Train another day", systemImage: "calendar")
                        }
                    }
                    Spacer()
                    NavigationLink(value: ProgramEditorDestination(program: plan.program)) {
                        Label("Edit program", systemImage: "pencil")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: Theme.Size.minimumTapTarget)

                if plan.exercises.isEmpty {
                    ContentUnavailableView(
                        "No exercises on \(plan.dayName)",
                        systemImage: "dumbbell",
                        description: Text("Add exercises in the program editor.")
                    )
                }
                ForEach(plan.exercises) { exercise in
                    PlannedExerciseCard(exercise: exercise)
                }
            }
        }
    }
}

/// "Consider a deload week" when strength dips on most lifts.
private struct DeloadWeekBanner: View {
    let onWhy: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Label(StrengthTrend.deloadTitle, systemImage: "battery.25")
                .font(.headline)
                .foregroundStyle(Theme.Palette.progressionDecrease)
            Text(StrengthTrend.deloadMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Why?", action: onWhy)
                Spacer()
                Button("Dismiss", action: onDismiss)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: Theme.Size.minimumTapTarget)
        }
        .card()
    }
}

private struct WorkoutInProgressCard: View {
    let workout: WorkoutInProgress

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Workout in progress")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .textCase(.uppercase)
                Text(workout.dayName)
                    .font(.largeTitle.bold())
                HStack(spacing: Theme.Spacing.xs) {
                    Text(workout.startedAt, style: .timer)
                        .monospacedDigit()
                    Text("·")
                    Text("\(workout.completedSets)/\(workout.totalSets) sets")
                        .monospacedDigit()
                }
                .font(.headline)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            NavigationLink(value: WorkoutTabView.Route.activeWorkout) {
                Label("Resume workout", systemImage: "play.fill")
            }
            .buttonStyle(.primary)
        }
        .card()
    }
}

private struct TodayHeaderView: View {
    let plan: TodayPlan

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            HStack(alignment: .firstTextBaseline) {
                Text(plan.dayPosition)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                Spacer()
                TagView(text: plan.programName, tint: .accentColor)
            }
            Text(plan.focus)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PlannedExerciseCard: View {
    let exercise: TodayPlan.ExerciseSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(exercise.name)
                    .font(.title3.weight(.semibold))
                Spacer()
                Text(exercise.setsAndReps)
                    .font(.headline)
                    .monospacedDigit()
            }
            HStack(spacing: Theme.Spacing.xs) {
                TagView(text: exercise.category.displayName)
                TagView(text: "Rest \(exercise.restRange.formatted)", systemImage: "timer")
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// Cardio mode placeholder until the cardio phase lands.
private struct CardioOverviewView: View {
    var body: some View {
        ContentUnavailableView(
            "Cardio",
            systemImage: "figure.walk",
            description: Text("Weekly cardio minutes, steps and live cardio sessions will appear here.")
        )
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return WorkoutTabView(services: preview.services)
        .environment(preview.services)
        .preferredColorScheme(.dark)
}
#endif
