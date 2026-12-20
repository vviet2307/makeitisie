import MakeitisieCore
import SwiftUI

/// Logs a weigh-in with steppers: ±0.1 kg (±0.2 lb) per tap, held to
/// repeat, plus ±1 kg (±2 lb) jumps. Logging a day again replaces its value.
struct LogWeightSheet: View {
    @State private var viewModel: LogWeightViewModel
    @State private var savedCount = 0
    @Environment(\.dismiss) private var dismiss
    private let onSaved: () -> Void

    init(source: any BodyWeightSource, unit: WeightUnit, lastKilograms: Double?, onSaved: @escaping () -> Void) {
        _viewModel = State(initialValue: LogWeightViewModel(source: source, unit: unit, lastKilograms: lastKilograms))
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.l) {
                ValueStepper(
                    title: "Body weight",
                    valueText: viewModel.valueText,
                    caption: viewModel.unit.symbol,
                    canDecrement: viewModel.canDecrement,
                    canIncrement: viewModel.canIncrement,
                    onDecrement: { viewModel.step(by: -viewModel.fineStep) },
                    onIncrement: { viewModel.step(by: viewModel.fineStep) }
                )

                HStack(spacing: Theme.Spacing.s) {
                    coarseButton(sign: -1)
                    coarseButton(sign: 1)
                }

                DatePicker("Date", selection: $viewModel.date, in: ...viewModel.latestDate, displayedComponents: .date)
                    .frame(minHeight: Theme.Size.minimumTapTarget)

                Spacer(minLength: 0)

                Button {
                    if viewModel.save() {
                        savedCount += 1
                        onSaved()
                        dismiss()
                    }
                } label: {
                    Label("Save", systemImage: "checkmark")
                }
                .buttonStyle(.primary)
            }
            .padding(Theme.Spacing.m)
            .navigationTitle("Log weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .errorAlert($viewModel.errorAlert)
            .sensoryFeedback(.success, trigger: savedCount)
        }
        .presentationDetents([.medium, .large])
    }

    private func coarseButton(sign: Double) -> some View {
        let step = viewModel.coarseStep
        let amount = step.formatted(.number.precision(.fractionLength(0)))
        return Button {
            viewModel.step(by: sign * step)
        } label: {
            Text("\(sign < 0 ? "−" : "+")\(amount) \(viewModel.unit.symbol)")
                .font(.headline)
                .monospacedDigit()
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
        }
        .buttonStyle(.bordered)
        .disabled(sign < 0 ? !viewModel.canDecrement : !viewModel.canIncrement)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return LogWeightSheet(source: preview.services.bodyWeight, unit: .kg, lastKilograms: 82.4, onSaved: {})
        .preferredColorScheme(.dark)
}
#endif
