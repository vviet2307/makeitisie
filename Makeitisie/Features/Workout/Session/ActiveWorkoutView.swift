import MakeitisieCore
import SwiftUI

/// Opens the exercise picker to add an exercise or swap one.
struct ExercisePickerRequest: Identifiable {
    enum Kind {
        case add
        case swap(SessionExercise)
    }

    let id = UUID()
    let kind: Kind
}

/// The lift logging screen: elapsed time and progress, one card per exercise,
/// and the rest timer pinned to the bottom (with whose turn it is in Duo
/// mode).
struct ActiveWorkoutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ActiveWorkoutViewModel
    @State private var pickerRequest: ExercisePickerRequest?
    @State private var removal = PresentedItem<SessionExercise>()
    @State private var isReordering = false
    @State private var isConfirmingFinish = false
    @State private var isConfirmingDiscard = false
    @State private var isChoosingPartner = false
    @State private var isShowingProgressionInfo = false

    private let services: AppServices

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: ActiveWorkoutViewModel(services: services))
    }

    var body: some View {
        screen
            .confirmationDialog(
                "Remove exercise?",
                isPresented: $removal.isPresented,
                titleVisibility: .visible,
                presenting: removal.item
            ) { sessionExercise in
                Button("Remove from this workout", role: .destructive) {
                    viewModel.remove(sessionExercise, alsoRemoveFromProgram: false)
                }
                if sessionExercise.plannedExercise != nil {
                    Button("Remove from the program too", role: .destructive) {
                        viewModel.remove(sessionExercise, alsoRemoveFromProgram: true)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Sets logged for this exercise in this workout are deleted too.")
            }
            .confirmationDialog("Finish workout?", isPresented: $isConfirmingFinish, titleVisibility: .visible) {
                if let end = viewModel.forgottenEnd {
                    Button("Finish at your last set, \(end.formatted(date: .omitted, time: .shortened))") {
                        viewModel.finish(at: end)
                    }
                    Button("Finish now") { viewModel.finish() }
                } else {
                    Button("Finish workout") { viewModel.finish() }
                }
                Button("Keep training", role: .cancel) {}
            } message: {
                Text(finishMessage)
            }
            .confirmationDialog("Discard workout?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) {
                    if viewModel.discard() {
                        Haptic.delete.play()
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Everything logged in this workout is deleted. The program stays on this day.")
            }
            .haptic(.delete, trigger: viewModel.deletedCount)
            .errorAlert($viewModel.errorAlert)
            .haptic(.success, trigger: viewModel.loggedCount)
            .haptic(.warning, trigger: viewModel.shortRestNotice) { _, notice in notice != nil }
            .haptic(.success, trigger: viewModel.completedWorkout?.id) { previous, current in
                previous == nil && current != nil
            }
            .onAppear { viewModel.load() }
    }

    private var screen: some View {
        content
            .background(Theme.Palette.screenBackground)
            .navigationTitle(viewModel.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .safeAreaInset(edge: .bottom) {
                bottomBars
            }
            .overlay(alignment: .top) {
                if let notice = viewModel.shortRestNotice {
                    ShortRestToast()
                        .padding(.top, Theme.Spacing.xs)
                        .slideTransition(from: .top)
                        .task(id: notice.id) {
                            try? await Task.sleep(for: .seconds(3))
                            withMotion { viewModel.clearShortRestNotice(notice) }
                        }
                }
            }
            .motionAnimation(.snappy, value: viewModel.shortRestNotice)
            .sheet(item: $pickerRequest) { request in
                picker(for: request)
            }
            .sheet(isPresented: $isChoosingPartner) {
                DuoSetupView(services: services, currentPartnerID: viewModel.currentPartnerID) { partner in
                    viewModel.startDuo(with: partner)
                }
            }
            .sheet(isPresented: $isReordering) {
                ReorderExercisesView(viewModel: viewModel)
            }
            .sheet(isPresented: $isShowingProgressionInfo) {
                ProgressionInfoView()
            }
            .sheet(item: $viewModel.completedWorkout, onDismiss: { dismiss() }) { completed in
                WorkoutSummaryView(completed: completed, unit: viewModel.weightUnit)
            }
    }

    /// The Duo turn bar and the rest timer, stacked above the tab bar.
    @ViewBuilder
    private var bottomBars: some View {
        if viewModel.session != nil {
            VStack(spacing: Theme.Spacing.xs) {
                if let partnerName = viewModel.partnerName {
                    DuoTurnBar(partnerName: partnerName, partner: viewModel.partnerClock) {
                        viewModel.swapTurn()
                    }
                }
                if viewModel.timerPhase != .idle {
                    RestTimerBar(
                        phase: viewModel.timerPhase,
                        partner: viewModel.partnerClock,
                        onStartSet: { viewModel.startSet() },
                        onExtend: { viewModel.extendRest() },
                        onShorten: { viewModel.shortenRest() },
                        onDismiss: { viewModel.dismissTimer() }
                    )
                }
            }
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.bottom, Theme.Spacing.xs)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .noSession:
            ContentUnavailableView(
                "No workout in progress",
                systemImage: "dumbbell",
                description: Text("Start a workout from the Workout tab.")
            )
        case let .failed(message):
            LoadFailedView(title: "Couldn't load the workout", message: message) {
                viewModel.load()
            }
        case .active:
            if let session = viewModel.session {
                workoutList(session)
            } else {
                // Finished: the summary sheet is on screen.
                Color.clear
            }
        }
    }

    private func workoutList(_ session: WorkoutSession) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    WorkoutHeaderView(
                        session: session,
                        completedSets: viewModel.completedSetCount,
                        totalSets: viewModel.totalSetCount
                    )

                    ForEach(viewModel.exercises) { sessionExercise in
                        ExerciseCardView(
                            sessionExercise: sessionExercise,
                            viewModel: viewModel,
                            onSwap: { pickerRequest = ExercisePickerRequest(kind: .swap(sessionExercise)) },
                            onRemove: { removal.present(sessionExercise) },
                            onWhy: { isShowingProgressionInfo = true }
                        )
                    }

                    Button {
                        pickerRequest = ExercisePickerRequest(kind: .add)
                    } label: {
                        Label("Add exercise", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                    }
                    .buttonStyle(.bordered)

                    Button("Finish workout") {
                        isConfirmingFinish = true
                    }
                    .buttonStyle(.primary)
                    .disabled(viewModel.completedSetCount == 0)
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.bottom, Theme.Spacing.xl)
            }
            .onChange(of: viewModel.draft?.setID) { _, focusedID in
                guard let focusedID else { return }
                withMotion(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(focusedID)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    pickerRequest = ExercisePickerRequest(kind: .add)
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
                Button {
                    isReordering = true
                } label: {
                    Label("Reorder exercises", systemImage: "arrow.up.arrow.down")
                }
                Divider()
                if let partnerName = viewModel.partnerName {
                    Button {
                        isChoosingPartner = true
                    } label: {
                        Label("Change partner (\(partnerName))", systemImage: "person.2")
                    }
                    Button {
                        viewModel.stopDuo()
                    } label: {
                        Label("Train alone", systemImage: "person")
                    }
                } else {
                    Button {
                        isChoosingPartner = true
                    } label: {
                        Label("Train with a partner", systemImage: "person.2")
                    }
                }
                Divider()
                Button {
                    isShowingProgressionInfo = true
                } label: {
                    Label(ProgressionGuide.title, systemImage: "questionmark.circle")
                }
                Divider()
                Button(role: .destructive) {
                    isConfirmingDiscard = true
                } label: {
                    Label("Discard workout", systemImage: "trash")
                }
            } label: {
                Label("Workout options", systemImage: "ellipsis.circle")
            }
            .disabled(viewModel.session == nil)
        }
    }

    @ViewBuilder
    private func picker(for request: ExercisePickerRequest) -> some View {
        switch request.kind {
        case .add:
            ExercisePickerView(
                services: services,
                title: "Add exercise",
                programToggleTitle: viewModel.hasProgramDay ? "Also add to the program" : nil
            ) { selection in
                viewModel.addExercise(selection.exercise, alsoAddToProgram: selection.alsoUpdateProgram)
            }
        case let .swap(sessionExercise):
            ExercisePickerView(
                services: services,
                title: "Swap \(sessionExercise.exercise?.name ?? "exercise")",
                programToggleTitle: sessionExercise.plannedExercise != nil ? "Also swap it in the program" : nil
            ) { selection in
                viewModel.swap(sessionExercise, with: selection.exercise, alsoUpdateProgram: selection.alsoUpdateProgram)
            }
        }
    }

    private var finishMessage: String {
        let pending = viewModel.pendingSetCount
        let sets = switch pending {
        case 0: "All planned sets are logged."
        case 1: "1 planned set wasn't logged and will be dropped."
        default: "\(pending) planned sets weren't logged and will be dropped."
        }
        guard viewModel.forgottenEnd != nil else { return sets }
        return "Your last set was a while ago. Finishing at that time keeps the duration right. \(sets)"
    }
}

private struct WorkoutHeaderView: View {
    let session: WorkoutSession
    let completedSets: Int
    let totalSets: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    if !session.programName.isEmpty {
                        Text(session.programName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                    }
                    if let startedAt = session.startedAt {
                        Text(startedAt, style: .timer)
                            .font(.largeTitle.bold())
                            .monospacedDigit()
                            .accessibilityLabel("Elapsed time")
                    }
                }
                Spacer(minLength: Theme.Spacing.xs)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(completedSets)/\(totalSets)")
                        .font(.title2.bold())
                        .monospacedDigit()
                    Text("sets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            ProgressView(value: Double(completedSets), total: Double(max(totalSets, 1)))
                .tint(Theme.Palette.completed)
        }
        .padding(.top, Theme.Spacing.xs)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    if let day = try? preview.services.programs.activeProgram()?.nextDay {
        _ = try? preview.services.workouts.start(day: day)
    }
    return NavigationStack {
        ActiveWorkoutView(services: preview.services)
    }
    .environment(preview.services)
    .preferredColorScheme(.dark)
}
#endif
