import MakeitisieCore
import SwiftUI

/// Daily targets: steppers by hand, or the calculator (Mifflin-St Jeor ×
/// activity − deficit, protein per kg, fat as a share with a floor).
struct TargetsView: View {
    private typealias Field = TargetsViewModel.InputField

    @State private var viewModel: TargetsViewModel
    @Environment(\.dismiss) private var dismiss

    init(services: AppServices) {
        _viewModel = State(initialValue: TargetsViewModel(nutrition: services.nutrition, settings: services.settings))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                Picker("Mode", selection: $viewModel.selectedMode) {
                    ForEach(TargetsViewModel.Mode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                switch viewModel.mode {
                case .manual:
                    manualContent
                case .calculator:
                    calculatorContent
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.bottom, Theme.Spacing.xl)
        }
        .background(Theme.Palette.screenBackground)
        .navigationTitle("Targets")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            saveButton
        }
        .sensoryFeedback(.success, trigger: viewModel.savedCount)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.loadIfNeeded() }
    }

    // MARK: - Manual

    private var manualContent: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            VStack(spacing: Theme.Spacing.m) {
                manualStepper(.kcal, title: "Calories", caption: "kcal a day, a cap")
                manualStepper(.protein, title: "Protein", caption: "g a day, a minimum")
                manualStepper(.fat, title: "Fat", caption: "g a day, a cap")
            }
            .card()

            if let warning = viewModel.manualWarning {
                NutritionWarningLabel(message: warning)
            }

            Footnote("Calories move by 50 and grams by 5 per tap; hold to repeat. New targets apply from today; earlier days keep theirs.")
        }
    }

    private func manualStepper(_ field: TargetsViewModel.ManualField, title: String, caption: String) -> some View {
        ValueStepper(
            title: title,
            valueText: viewModel.manualText(field),
            caption: caption,
            canDecrement: viewModel.canStep(field, by: -1),
            canIncrement: viewModel.canStep(field, by: 1),
            onDecrement: { viewModel.step(field, by: -1) },
            onIncrement: { viewModel.step(field, by: 1) }
        )
    }

    // MARK: - Calculator

    private var calculatorContent: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ProgressSectionHeader(title: "You", systemImage: "person")
                VStack(spacing: Theme.Spacing.m) {
                    Picker("Sex", selection: $viewModel.sex) {
                        ForEach(BiologicalSex.allCases) { sex in
                            Text(sex.displayName).tag(sex)
                        }
                    }
                    .pickerStyle(.segmented)
                    inputStepper(.bodyWeight, title: "Body weight")
                    inputStepper(.height, title: "Height")
                    inputStepper(.age, title: "Age")
                }
                .card()
                Footnote("Body weight starts from your latest weigh-in. Height, age and sex are kept for later suggestions.")
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ProgressSectionHeader(title: "Activity", systemImage: "figure.walk")
                Picker("Activity", selection: $viewModel.activityLevel) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.displayName).tag(level)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
                .card()
                Footnote("Your typical week, training included: sedentary is a desk job and little else; very active is hard training most days.")
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ProgressSectionHeader(title: "Goal", systemImage: "flag")
                VStack(spacing: Theme.Spacing.m) {
                    inputStepper(.deficit, title: "Deficit")
                    Toggle("Goal weight", isOn: $viewModel.usesGoalWeight)
                        .font(.body.weight(.semibold))
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                    if viewModel.usesGoalWeight {
                        inputStepper(.goalWeight, title: "Goal weight")
                        Picker("Protein per kg of", selection: $viewModel.proteinBasis) {
                            ForEach(ProteinBasis.allCases) { basis in
                                Text(basis.displayName).tag(basis)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                .card()
                if let note = viewModel.bmiNote {
                    Footnote(viewModel.usesGoalWeight ? note : "\(note) Turn on goal weight to use it.")
                }
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                ProgressSectionHeader(title: "Macros", systemImage: "chart.pie")
                VStack(spacing: Theme.Spacing.m) {
                    inputStepper(.proteinPerKg, title: "Protein")
                    inputStepper(.fatShare, title: "Fat")
                }
                .card()
                Footnote("1.6–2.4 g of protein per kg keeps muscle in a deficit. Fat stays at 20–35 % of calories and never under 0.6 g per kg.")
            }

            if let suggestion = viewModel.suggestion {
                SuggestionCard(suggestion: suggestion)
            }
        }
    }

    private func inputStepper(_ field: Field, title: String) -> some View {
        ValueStepper(
            title: title,
            valueText: viewModel.text(field),
            caption: viewModel.caption(field),
            canDecrement: viewModel.canStep(field, by: -1),
            canIncrement: viewModel.canStep(field, by: 1),
            onDecrement: { viewModel.step(field, by: -1) },
            onIncrement: { viewModel.step(field, by: 1) }
        )
    }

    // MARK: - Save

    private var saveButton: some View {
        Button {
            if viewModel.save() {
                dismiss()
            }
        } label: {
            Label(viewModel.mode == .manual ? "Save targets" : "Use these targets", systemImage: "checkmark")
        }
        .buttonStyle(.primary)
        .disabled(viewModel.mode == .calculator && viewModel.suggestion == nil)
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(.bar)
    }
}

/// The calculator's result: targets, how they were reached and warnings.
private struct SuggestionCard: View {
    let suggestion: TargetSuggestion

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Suggested targets")
                .font(.headline)

            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                TargetValue(title: "Calories", value: suggestion.targets.kcal.formatted(), unit: "kcal")
                TargetValue(title: "Protein", value: "\(suggestion.targets.proteinG)", unit: "g")
                TargetValue(title: "Fat", value: "\(suggestion.targets.fatG)", unit: "g")
            }

            Text("Maintenance about \(suggestion.maintenanceKcal.formatted()) kcal (BMR \(suggestion.bmr.formatted()) kcal).")
                .font(.footnote)
                .foregroundStyle(.secondary)

            ForEach(suggestion.warnings.map(\.message), id: \.self) { message in
                NutritionWarningLabel(message: message)
            }
        }
        .card()
        .accessibilityElement(children: .contain)
    }
}

private struct TargetValue: View {
    let title: String
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(unit)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value) \(unit)")
    }
}

private struct Footnote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        TargetsView(services: preview.services)
    }
    .preferredColorScheme(.dark)
}
#endif
