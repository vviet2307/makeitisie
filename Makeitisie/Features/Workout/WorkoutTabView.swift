import MakeitisieCore
import SwiftUI

/// Tab 1. Lift and Cardio share one screen, switched by a segmented control
/// that remembers the last mode.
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
        case activeCardio
    }

    private let services: AppServices
    @State private var viewModel: WorkoutTabViewModel
    @State private var cardioViewModel: CardioHomeViewModel
    @AppStorage("workoutTab.mode") private var mode: Mode = .lift
    @State private var path = NavigationPath()
    @State private var isShowingProgressionInfo = false
    /// The type whose start sheet is open.
    @State private var startingCardioType: CardioType?
    /// Set by the start sheet; the live screen opens once the sheet is gone.
    @State private var didStartCardio = false
    @State private var isLoggingPastCardio = false

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: WorkoutTabViewModel(services: services))
        _cardioViewModel = State(initialValue: CardioHomeViewModel(services: services))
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
                            onDismissDeload: { withMotion { viewModel.dismissDeloadWeek() } },
                            onRetry: { viewModel.load() }
                        )
                    case .cardio:
                        CardioHomeView(
                            viewModel: cardioViewModel,
                            isLiftInProgress: isLiftInProgress,
                            onChoose: { type in startingCardioType = type },
                            onStartAgain: { startCardioAgain() },
                            onLogPast: { isLoggingPastCardio = true }
                        )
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
                case .activeCardio:
                    LiveCardioView(services: services)
                }
            }
            .navigationDestination(for: ProgramEditorDestination.self) { destination in
                ProgramEditorView(program: destination.program, services: services)
            }
            .errorAlert($viewModel.errorAlert)
            .sheet(isPresented: $isShowingProgressionInfo) {
                ProgressionInfoView()
            }
            .sheet(item: $startingCardioType, onDismiss: { openStartedCardio() }) { type in
                CardioStartSheet(type: type, cardio: services.cardio) {
                    didStartCardio = true
                }
            }
            .sheet(isPresented: $isLoggingPastCardio) {
                CardioFinishSheet(mode: .past, services: services) {
                    cardioViewModel.load()
                }
            }
            .onAppear {
                viewModel.load()
                cardioViewModel.load()
                if viewModel.consumeRestoreRequest() {
                    mode = .lift
                    path.append(Route.activeWorkout)
                } else if cardioViewModel.consumeRestoreRequest() {
                    mode = .cardio
                    path.append(Route.activeCardio)
                }
            }
        }
        // A workout reopened at launch is pushed from `onAppear`, and iOS then
        // doesn't call `onAppear` again on the way back. Without this, a
        // finished workout would keep its Resume button.
        .onChange(of: path.isEmpty) { _, isEmpty in
            guard isEmpty else { return }
            viewModel.load()
            cardioViewModel.load()
        }
    }

    private var isLiftInProgress: Bool {
        if case .inProgress = viewModel.liftState { true } else { false }
    }

    /// One tap: the last type again, unless the HIIT notice needs a look.
    private func startCardioAgain() {
        switch cardioViewModel.startAgain() {
        case .started:
            path.append(Route.activeCardio)
        case let .needsReview(type):
            startingCardioType = type
        case .failed:
            break
        }
    }

    private func openStartedCardio() {
        guard didStartCardio else { return }
        didStartCardio = false
        cardioViewModel.load()
        path.append(Route.activeCardio)
    }
}

/// Lift mode: the next program day with Start, or the workout in progress.
private struct LiftOverviewView: View {
    let state: WorkoutTabViewModel.LiftState
    let isDeloadWeekDue: Bool
    let onStart: (ProgramDay) -> Void
    let onWhy: () -> Void
    let onDismissDeload: () -> Void
    let onRetry: () -> Void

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
                    .buttonStyle(.compactPrimary)
            }
        case let .emptyProgram(name):
            ContentUnavailableView {
                Label("\(name) has no days", systemImage: "calendar.badge.exclamationmark")
            } description: {
                Text("Add days to the program or choose another one.")
            } actions: {
                NavigationLink("Open programs", value: WorkoutTabView.Route.programs)
                    .buttonStyle(.compactPrimary)
            }
        case let .failed(message):
            LoadFailedView(title: "Couldn't load today's workout", message: message, onRetry: onRetry)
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
            AdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(plan.dayPosition)
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                Spacer(minLength: Theme.Spacing.xs)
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
            AdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(exercise.name)
                    .font(.title3.weight(.semibold))
                Spacer(minLength: Theme.Spacing.xs)
                Text(exercise.setsAndReps)
                    .font(.headline)
                    .monospacedDigit()
            }
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                TagView(text: exercise.category.displayName)
                TagView(text: "Rest \(exercise.restRange.formatted)", systemImage: "timer")
            }
        }
        .card()
        .accessibilityElement(children: .combine)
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
