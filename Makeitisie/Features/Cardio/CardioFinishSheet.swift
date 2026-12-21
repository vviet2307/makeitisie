import MakeitisieCore
import SwiftUI

/// Ends a session (or logs a past one): duration first, then optional
/// distance, heart rate, effort and machine settings, with a live calorie
/// estimate that is always shown as approximate.
struct CardioFinishSheet: View {
    @State private var viewModel: CardioFinishViewModel
    @State private var isConfirmingDiscard = false
    @Environment(\.dismiss) private var dismiss
    private let onDone: () -> Void

    /// - Parameter onDone: Called after the session is saved or discarded.
    init(mode: CardioFinishViewModel.Mode, services: AppServices, onDone: @escaping () -> Void) {
        _viewModel = State(initialValue: CardioFinishViewModel(
            mode: mode,
            cardio: services.cardio,
            settings: services.settings
        ))
        self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    if viewModel.isPast {
                        CardioSection(title: "Session") {
                            pastSessionFields
                        }
                    }

                    CardioSection(title: "Time") {
                        durationFields
                    }

                    CardioSection(title: "Details · optional") {
                        detailFields
                    }

                    if !viewModel.type.settings.isEmpty {
                        CardioSection(title: "Machine") {
                            MachineSettingsSteppers(
                                type: viewModel.type,
                                unit: viewModel.distanceUnit,
                                machine: $viewModel.machine
                            )
                        }
                    }

                    if let estimate = viewModel.estimate {
                        CardioEstimateCard(
                            estimate: estimate,
                            methodNote: viewModel.methodNote,
                            weightNote: viewModel.weightNote
                        )
                    }

                    if !viewModel.isPast {
                        Button(role: .destructive) {
                            isConfirmingDiscard = true
                        } label: {
                            Label("Discard session", systemImage: "trash")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(Theme.Spacing.m)
            }
            .background(Theme.Palette.screenBackground)
            .safeAreaInset(edge: .bottom) {
                saveBar
            }
            .navigationTitle(viewModel.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(viewModel.isPast ? "Cancel" : "Keep going") { dismiss() }
                }
            }
            .confirmationDialog("Discard session?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard session", role: .destructive) {
                    if viewModel.discard() {
                        Haptic.delete.play()
                        onDone()
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The session is deleted and doesn't count as a cardio day.")
            }
            .errorAlert($viewModel.errorAlert)
            .haptic(.success, trigger: viewModel.savedCount)
        }
        .interactiveDismissDisabled(!viewModel.isPast)
    }

    private var pastSessionFields: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            // Outside a Form a menu picker shows no label, so add one.
            LabeledContent("Type") {
                Picker("Type", selection: $viewModel.type) {
                    ForEach(CardioType.allCases) { type in
                        Label(type.displayName, systemImage: type.symbol).tag(type)
                    }
                }
                .labelsHidden()
            }
            .frame(minHeight: Theme.Size.minimumTapTarget)
            DatePicker(
                "Started",
                selection: $viewModel.startedAt,
                in: ...viewModel.latestStart,
                displayedComponents: [.date, .hourAndMinute]
            )
            .frame(minHeight: Theme.Size.minimumTapTarget)
        }
    }

    private var durationFields: some View {
        VStack(spacing: Theme.Spacing.s) {
            ValueStepper(
                title: "Duration",
                valueText: viewModel.durationText,
                canDecrement: viewModel.canStepDuration(byMinutes: -CardioRules.durationStepMinutes),
                canIncrement: viewModel.canStepDuration(byMinutes: CardioRules.durationStepMinutes),
                onDecrement: { viewModel.stepDuration(byMinutes: -CardioRules.durationStepMinutes) },
                onIncrement: { viewModel.stepDuration(byMinutes: CardioRules.durationStepMinutes) }
            )
            HStack(spacing: Theme.Spacing.s) {
                coarseDurationButton(sign: -1)
                coarseDurationButton(sign: 1)
            }
            if !viewModel.isPast {
                Text("Forgot to stop? Set the time you actually trained.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var detailFields: some View {
        VStack(spacing: Theme.Spacing.m) {
            if viewModel.showsDistance {
                OptionalValueStepper(
                    title: "Distance",
                    valueText: viewModel.distanceText,
                    caption: viewModel.distanceUnit.symbol,
                    canDecrement: viewModel.canStepDistance(by: -1),
                    canIncrement: viewModel.canStepDistance(by: 1),
                    onAdd: { viewModel.addDistance() },
                    onRemove: { viewModel.removeDistance() },
                    onDecrement: { viewModel.stepDistance(by: -1) },
                    onIncrement: { viewModel.stepDistance(by: 1) }
                )
                Divider()
            }
            OptionalValueStepper(
                title: "Avg heart rate",
                valueText: viewModel.heartRateText,
                caption: viewModel.heartRateCaption,
                canDecrement: viewModel.canStepHeartRate(by: -1),
                canIncrement: viewModel.canStepHeartRate(by: 1),
                onAdd: { viewModel.addHeartRate() },
                onRemove: { viewModel.removeHeartRate() },
                onDecrement: { viewModel.stepHeartRate(by: -1) },
                onIncrement: { viewModel.stepHeartRate(by: 1) }
            )
            Divider()
            OptionalValueStepper(
                title: "Effort (RPE)",
                addTitle: "Add effort (RPE 1–10)",
                valueText: viewModel.rpeText,
                caption: viewModel.rpeCaption,
                canDecrement: viewModel.canStepRPE(by: -1),
                canIncrement: viewModel.canStepRPE(by: 1),
                onAdd: { viewModel.addRPE() },
                onRemove: { viewModel.removeRPE() },
                onDecrement: { viewModel.stepRPE(by: -1) },
                onIncrement: { viewModel.stepRPE(by: 1) }
            )
        }
    }

    private var saveBar: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if let message = viewModel.validationMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Palette.restOver)
            }
            Button {
                if viewModel.save() {
                    onDone()
                    dismiss()
                }
            } label: {
                Label("Save session", systemImage: "checkmark")
            }
            .buttonStyle(.primary)
            .disabled(viewModel.validationMessage != nil)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(.bar)
    }

    private func coarseDurationButton(sign: Int) -> some View {
        let minutes = sign * CardioStepping.coarseDurationMinutes
        return Button {
            viewModel.stepDuration(byMinutes: minutes)
        } label: {
            Text("\(sign < 0 ? "−" : "+")\(CardioStepping.coarseDurationMinutes) min")
                .font(.headline)
                .monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
        }
        .buttonStyle(.bordered)
        .disabled(!viewModel.canStepDuration(byMinutes: minutes))
    }
}

/// "≈ 320 kcal" with how it was worked out and how far off it may be.
private struct CardioEstimateCard: View {
    let estimate: CardioEnergyEstimate
    let methodNote: String?
    let weightNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("Estimated burn")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(estimate.label)
                .font(.largeTitle.bold())
                .monospacedDigit()
                .contentTransition(.numericText())
                .motionAnimation(.snappy, value: estimate.kcal)
            ForEach([methodNote, weightNote, CardioFormat.accuracyNote].compactMap { $0 }, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}
