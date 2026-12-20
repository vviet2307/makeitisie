import MakeitisieCore
import SwiftUI

/// One exercise in the active workout: plan, last performance, and its set
/// rows. The focused row expands into the logging editor.
struct ExerciseCardView: View {
    let sessionExercise: SessionExercise
    let viewModel: ActiveWorkoutViewModel
    let onSwap: () -> Void
    let onRemove: () -> Void

    var body: some View {
        let rows = viewModel.rows(of: sessionExercise)
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            header(setCount: rows.count)

            if let last = viewModel.lastPerformanceText(for: sessionExercise) {
                Label(last, systemImage: "clock.arrow.circlepath")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: Theme.Spacing.xs) {
                ForEach(rows) { set in
                    Group {
                        if viewModel.isFocused(set) {
                            FocusedSetEditor(set: set, sessionExercise: sessionExercise, viewModel: viewModel)
                        } else {
                            SetRowView(set: set, viewModel: viewModel) {
                                withAnimation(.snappy) { viewModel.focus(set) }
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
                HStack(spacing: Theme.Spacing.xs) {
                    TagView(text: "\(setCount) × \(sessionExercise.repRange.formatted)")
                    TagView(text: sessionExercise.restRange.formatted, systemImage: "timer")
                    if sessionExercise.isSessionSwap {
                        TagView(text: "Swapped", systemImage: "arrow.left.arrow.right", tint: .orange)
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

/// A collapsed set row. Tap to edit (or log) it.
struct SetRowView: View {
    let set: LoggedSet
    let viewModel: ActiveWorkoutViewModel
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: Theme.Spacing.s) {
                Text("\(set.setIndex + 1)")
                    .font(.headline)
                    .monospacedDigit()
                    .frame(width: 30, height: 30)
                    .background(Theme.Palette.controlBackground, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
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
                    Label(DurationFormatting.clock(restBefore), systemImage: "timer")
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
        .accessibilityLabel("Set \(set.setIndex + 1), \(valueText), \(set.isCompleted ? "logged" : "planned")")
        .accessibilityHint(set.isCompleted ? "Edit this set" : "Select to log this set")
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
            VStack(spacing: Theme.Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Set \(set.setIndex + 1)")
                        .font(.headline)
                    Text("Target \(sessionExercise.repRange.formatted) reps")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
                    Label(set.isCompleted ? "Save changes" : "Log set", systemImage: "checkmark")
                }
                .buttonStyle(.primary)
            }
            .padding(Theme.Spacing.s)
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
    }
}
