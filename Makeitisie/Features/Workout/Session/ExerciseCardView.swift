import MakeitisieCore
import SwiftUI

/// One exercise in the active workout: plan, last performance, progression
/// hint, and its set rows (in Duo mode the partner's next to the user's).
/// The focused row expands into the logging editor.
struct ExerciseCardView: View {
    let sessionExercise: SessionExercise
    let viewModel: ActiveWorkoutViewModel
    let onSwap: () -> Void
    let onRemove: () -> Void
    /// Opens the "Why?" sheet.
    let onWhy: () -> Void

    var body: some View {
        let rows = viewModel.rows(of: sessionExercise)
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            header(setCount: viewModel.myRows(of: sessionExercise).count)

            if let last = viewModel.lastPerformanceText(for: sessionExercise) {
                Label(last, systemImage: "clock.arrow.circlepath")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let hint = viewModel.progressionHint(for: sessionExercise) {
                ProgressionHintTag(hint: hint, onWhy: onWhy)
                    .id(hint)
            }

            VStack(spacing: Theme.Spacing.xs) {
                ForEach(rows) { set in
                    Group {
                        if viewModel.isFocused(set) {
                            FocusedSetEditor(set: set, sessionExercise: sessionExercise, viewModel: viewModel)
                        } else {
                            SetRowView(set: set, viewModel: viewModel) {
                                withMotion(.snappy) { viewModel.focus(set) }
                            }
                        }
                    }
                    .id(set.persistentModelID)
                }
            }

            Button {
                viewModel.addSet(to: sessionExercise)
            } label: {
                Label("Add set", systemImage: "plus.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: Theme.Size.minimumTapTarget)
            }
        }
        .card()
    }

    private func header(setCount: Int) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(sessionExercise.exercise?.name ?? "Exercise")
                    .font(.title3.weight(.semibold))
                AdaptiveStack(spacing: Theme.Spacing.xs) {
                    TagView(text: "\(setCount) × \(sessionExercise.repRange.formatted)")
                    TagView(text: sessionExercise.restRange.formatted, systemImage: "timer")
                    if sessionExercise.isSessionSwap {
                        TagView(text: "Swapped", systemImage: "arrow.left.arrow.right", tint: Theme.Palette.sessionChange)
                    }
                }
            }
            Spacer()
            Menu {
                Button(action: onSwap) {
                    Label("Swap exercise", systemImage: "arrow.left.arrow.right")
                }
                Button(role: .destructive, action: onRemove) {
                    Label("Remove exercise", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title2)
                    .frame(width: Theme.Size.minimumTapTarget, height: Theme.Size.minimumTapTarget)
            }
            .accessibilityLabel("Options for \(sessionExercise.exercise?.name ?? "exercise")")
        }
    }
}

/// A collapsed set row. Tap to edit (or log) it. Partner rows carry the
/// partner's name and colour.
struct SetRowView: View {
    let set: LoggedSet
    let viewModel: ActiveWorkoutViewModel
    let onSelect: () -> Void

    var body: some View {
        let partnerName = viewModel.performerName(of: set)
        Button(action: onSelect) {
            HStack(spacing: Theme.Spacing.s) {
                Text("\(set.setIndex + 1)")
                    .font(.headline)
                    .monospacedDigit()
                    .frame(width: 30, height: 30)
                    .background(
                        partnerName == nil ? Theme.Palette.controlBackground : Theme.Palette.partner.opacity(0.25),
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 2) {
                    if let partnerName {
                        Text(partnerName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.Palette.partner)
                            .adaptiveLineLimit(1)
                    }
                    Text(valueText)
                        .font(.body.weight(set.isCompleted ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(set.isCompleted ? .primary : .secondary)
                    if let rir = set.rir {
                        Text("RIR \(rir)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if let restBefore = set.restBefore, let status = set.restStatus {
                    Label(restText(restBefore, status: status), systemImage: "timer")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(status.color)
                        .accessibilityLabel("Rested \(DurationFormatting.clock(restBefore)), \(status.timerLabel)")
                }

                Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(set.isCompleted ? Theme.Palette.completed : Color.secondary)
            }
            .frame(minHeight: Theme.Size.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(partnerName.map { "\($0)'s set" } ?? "Set") \(set.setIndex + 1), \(valueText), \(set.isCompleted ? "logged" : "planned")")
        .accessibilityHint(set.isCompleted ? "Edit this set" : "Select to log this set")
    }

    /// "1:10 short", "2:30" or "4:45 long".
    private func restText(_ seconds: TimeInterval, status: RestStatus) -> String {
        let clock = DurationFormatting.clock(seconds)
        return status.loggedNote.map { "\(clock) \($0)" } ?? clock
    }

    private var valueText: String {
        let reps = set.achievedReps ?? set.targetReps
        return "\(viewModel.weightText(set.weightKg, for: set.exercise)) × \(reps)"
    }
}

/// The expanded editor for the focused set: weight and reps steppers, optional
/// RIR, and the Log button (one tap when the pre-filled values are right).
struct FocusedSetEditor: View {
    let set: LoggedSet
    let sessionExercise: SessionExercise
    @Bindable var viewModel: ActiveWorkoutViewModel

    var body: some View {
        if let draft = viewModel.draft {
            let partnerName = viewModel.performerName(of: set)
            VStack(spacing: Theme.Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                        Text(partnerName.map { "\($0) · Set \(set.setIndex + 1)" } ?? "Set \(set.setIndex + 1)")
                            .font(.headline)
                            .foregroundStyle(partnerName == nil ? Color.primary : Theme.Palette.partner)
                        Text("Target \(sessionExercise.repRange.formatted) reps")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Menu {
                        if set.isCompleted {
                            Button {
                                viewModel.undoFocusedSet()
                            } label: {
                                Label("Undo log", systemImage: "arrow.uturn.backward")
                            }
                        }
                        Button(role: .destructive) {
                            viewModel.removeFocusedSet()
                        } label: {
                            Label("Remove set", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.title3)
                            .frame(width: Theme.Size.minimumTapTarget, height: Theme.Size.minimumTapTarget)
                    }
                    .accessibilityLabel("Set options")
                }

                ValueStepper(
                    title: "Weight",
                    valueText: viewModel.weightText(draft.weightKg, for: sessionExercise.exercise),
                    caption: "Step \(WeightFormatter.string(fromKilograms: viewModel.weightStepper.unit.toKilograms(viewModel.weightStepper.step), unit: viewModel.weightUnit))",
                    canDecrement: viewModel.weightStepper.canDecrement(kilograms: draft.weightKg),
                    canIncrement: viewModel.weightStepper.canIncrement(kilograms: draft.weightKg),
                    onDecrement: { viewModel.decrementWeight() },
                    onIncrement: { viewModel.incrementWeight() }
                )

                ValueStepper(
                    title: "Reps",
                    valueText: "\(draft.reps)",
                    canDecrement: draft.reps > SetLoggingLimits.reps.lowerBound,
                    canIncrement: draft.reps < SetLoggingLimits.reps.upperBound,
                    onDecrement: { viewModel.decrementReps() },
                    onIncrement: { viewModel.incrementReps() }
                )

                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text("Reps in reserve (optional)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("Reps in reserve", selection: $viewModel.rir) {
                        Text("–").tag(Int?.none)
                        ForEach(SetLoggingLimits.rir, id: \.self) { value in
                            Text(value == SetLoggingLimits.rir.upperBound ? "\(value)+" : "\(value)")
                                .tag(Int?.some(value))
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Button {
                    viewModel.logFocusedSet()
                } label: {
                    Label(logTitle(partnerName: partnerName), systemImage: "checkmark")
                }
                .buttonStyle(.primary)
            }
            .padding(Theme.Spacing.s)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(partnerName == nil ? Color.accentColor : Theme.Palette.partner, lineWidth: 2)
            }
        }
    }

    /// "Log set", "Log Alex's set" or "Save changes".
    private func logTitle(partnerName: String?) -> String {
        if set.isCompleted { return "Save changes" }
        return partnerName.map { "Log \($0)'s set" } ?? "Log set"
    }
}
