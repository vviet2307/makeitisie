import MakeitisieCore
import SwiftData
import SwiftUI

/// A finished workout with every set. Tap a set to correct it.
struct WorkoutDetailView: View {
    @State private var viewModel: WorkoutDetailViewModel
    @State private var correction: SetCorrection?
    @FocusState private var isEditingNotes: Bool
    @Environment(\.dismiss) private var dismiss

    init(workoutID: PersistentIdentifier, services: AppServices) {
        _viewModel = State(initialValue: WorkoutDetailViewModel(workoutID: workoutID, services: services))
    }

    var body: some View {
        content
            .navigationTitle(viewModel.workout?.title ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let workout = viewModel.workout { viewModel.deletion.present(workout) }
                    } label: {
                        Label("Delete workout", systemImage: "trash")
                    }
                    .disabled(viewModel.workout == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isEditingNotes = false }
                }
            }
            .deleteWorkoutDialog($viewModel.deletion) { _ in viewModel.deleteWorkout() }
            .sheet(item: $correction) { correction in
                SetCorrectionSheet(correction: correction, viewModel: viewModel)
            }
            .haptic(.success, trigger: viewModel.savedCount)
            .haptic(.delete, trigger: viewModel.deletedCount)
            .errorAlert($viewModel.errorAlert)
            .onAppear { viewModel.load() }
            .onChange(of: isEditingNotes) { _, isEditing in
                if !isEditing { viewModel.commitNotes() }
            }
            .onChange(of: viewModel.isDeleted) { _, isDeleted in
                guard isDeleted else { return }
                Haptic.delete.play()
                dismiss()
            }
            .onDisappear { viewModel.commitNotes() }
    }

    @ViewBuilder
    private var content: some View {
        if let workout = viewModel.workout {
            List {
                Section {
                    summary(of: workout)
                }
                ForEach(workout.exercises) { entry in
                    Section(entry.name) {
                        ForEach(entry.sets) { set in
                            setRow(set, in: entry)
                        }
                    }
                }
                Section {
                    TextField("How did it go?", text: $viewModel.notes, axis: .vertical)
                        .lineLimit(2...8)
                        .focused($isEditingNotes)
                } header: {
                    Text("Notes")
                } footer: {
                    Text("Tap a set to correct it. Charts, records and your next suggestions follow.")
                }
            }
        } else if let failure = viewModel.loadFailure {
            LoadFailedView(title: "Couldn't load the workout", message: failure) { viewModel.load() }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func summary(of workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(workout.startedAt, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    .font(.headline)
                Text(timesText(of: workout))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if let partnerName = workout.partnerName {
                    TagView(text: "With \(partnerName)", systemImage: "person.2.fill", tint: Theme.Palette.partner)
                }
            }
            AdaptiveGrid(columns: 3) {
                StatTile(title: "Duration", value: DurationFormatting.clock(workout.duration))
                StatTile(title: "Sets", value: "\(workout.setCount)")
                StatTile(title: "Volume", value: HistoryFormat.volume(workout.volumeKg, unit: viewModel.weightUnit))
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }

    /// "Upper/Lower 4-Day · 18:02–19:04"
    private func timesText(of workout: WorkoutRecord) -> String {
        let times = "\(workout.startedAt.formatted(date: .omitted, time: .shortened))–\(workout.endedAt.formatted(date: .omitted, time: .shortened))"
        return workout.programName.isEmpty ? times : "\(workout.programName) · \(times)"
    }

    private func setRow(_ set: WorkoutRecord.SetEntry, in entry: WorkoutRecord.Entry) -> some View {
        Button {
            correction = SetCorrection(set: set, entry: entry)
        } label: {
            WorkoutSetRow(set: set, valueText: viewModel.valueText(for: set, in: entry))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Correct this set")
        .swipeActions {
            Button(role: .destructive) {
                withMotion { _ = viewModel.deleteSet(set.id) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

private struct WorkoutSetRow: View {
    let set: WorkoutRecord.SetEntry
    let valueText: String

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Text("\(set.number)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .frame(width: 28, height: 28)
                .background(
                    set.partnerName == nil ? Theme.Palette.controlBackground : Theme.Palette.partner.opacity(0.25),
                    in: Circle()
                )
            VStack(alignment: .leading, spacing: 2) {
                if let partnerName = set.partnerName {
                    Text(partnerName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.Palette.partner)
                }
                if let exerciseName = set.exerciseName {
                    Text(exerciseName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(valueText)
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Theme.Spacing.xs)
            if let restBefore = set.restBefore, let status = set.restStatus {
                let clock = DurationFormatting.clock(restBefore)
                Label(status.loggedNote.map { "\(clock) \($0)" } ?? clock, systemImage: "timer")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(status.color)
                    .accessibilityLabel("Rested \(clock), \(status.timerLabel)")
            }
        }
        .frame(minHeight: Theme.Size.minimumTapTarget)
        .contentShape(Rectangle())
        // Lists start the divider at a row's label text, which here is the
        // rest time on the right.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .accessibilityElement(children: .combine)
    }

    private var detail: String? {
        let parts = [set.isWarmup ? "Warm-up" : nil, set.rir.map { "RIR \($0)" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Weight, reps and RIR of a logged set, with the logging screen's controls.
private struct SetCorrectionSheet: View {
    @State var correction: SetCorrection
    let viewModel: WorkoutDetailViewModel
    @State private var isTypingWeight = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Spacing.l) {
                    ValueStepper(
                        title: "Weight",
                        valueText: viewModel.weightText(correction.weightKg, isBodyweight: correction.isBodyweight),
                        caption: "Tap to type",
                        canDecrement: viewModel.weightStepper.canDecrement(kilograms: correction.weightKg),
                        canIncrement: viewModel.weightStepper.canIncrement(kilograms: correction.weightKg),
                        onDecrement: { correction.weightKg = viewModel.weightStepper.decrement(kilograms: correction.weightKg) },
                        onIncrement: { correction.weightKg = viewModel.weightStepper.increment(kilograms: correction.weightKg) },
                        onTypeValue: { isTypingWeight = true }
                    )
                    ValueStepper(
                        title: "Reps",
                        valueText: "\(correction.reps)",
                        canDecrement: correction.reps > SetLoggingLimits.reps.lowerBound,
                        canIncrement: correction.reps < SetLoggingLimits.reps.upperBound,
                        onDecrement: { correction.reps -= 1 },
                        onIncrement: { correction.reps += 1 }
                    )
                    RepsInReservePicker(selection: $correction.rir)
                    Button {
                        if viewModel.save(correction) { dismiss() }
                    } label: {
                        Label("Save changes", systemImage: "checkmark")
                    }
                    .buttonStyle(.primary)
                }
                .padding(Theme.Spacing.m)
            }
            .navigationTitle(correction.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .weightEntryAlert(isPresented: $isTypingWeight, kilograms: correction.weightKg, unit: viewModel.weightUnit) {
                correction.weightKg = $0
            }
        }
        .presentationDetents([.medium, .large])
    }
}
