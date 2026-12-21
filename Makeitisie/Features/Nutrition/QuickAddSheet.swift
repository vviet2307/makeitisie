import MakeitisieCore
import SwiftUI

/// Quick add: calories, protein and fat on the number pad, an optional
/// name, and "Save to My foods" for one-tap re-adding later.
struct QuickAddSheet: View {
    @State private var viewModel: QuickAddViewModel
    @FocusState private var focusedField: QuickAddViewModel.Field?
    @Environment(\.dismiss) private var dismiss
    private let onLogged: () -> Void

    init(nutrition: NutritionService, day: Date, onLogged: @escaping () -> Void) {
        _viewModel = State(initialValue: QuickAddViewModel(nutrition: nutrition, day: day))
        self.onLogged = onLogged
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    numberRow("Calories", text: $viewModel.kcalText, unit: "kcal", field: .kcal, allowsDecimals: false)
                    numberRow("Protein", text: $viewModel.proteinText, unit: "g", field: .protein, allowsDecimals: true)
                    numberRow("Fat", text: $viewModel.fatText, unit: "g", field: .fat, allowsDecimals: true)
                } header: {
                    if let note = viewModel.dayNote {
                        Text(note)
                    }
                } footer: {
                    if let problem = viewModel.problem {
                        NutritionWarningLabel(message: problem)
                    } else if viewModel.showsCalorieHint {
                        NutritionWarningLabel(message: "Protein and fat alone come to more calories than entered. Worth a second look.")
                    }
                }

                Section {
                    TextField("Name (optional)", text: $viewModel.name)
                        .focused($focusedField, equals: .name)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .onSubmit { add() }
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                    Toggle("Save to My foods", isOn: $viewModel.saveAsFood)
                        .disabled(!viewModel.hasName)
                        .frame(minHeight: Theme.Size.minimumTapTarget)
                } footer: {
                    Text(viewModel.hasName
                        ? "Saved foods sit at the top of the Nutrition tab: one tap adds them again."
                        : "Give it a name to save it for one-tap adding.")
                }
            }
            .navigationTitle("Add food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if let next = focusedField?.next {
                        Button("Next") { focusedField = next }
                    } else {
                        Button("Done") { focusedField = nil }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    add()
                } label: {
                    Label("Add", systemImage: "plus")
                }
                .buttonStyle(.primary)
                .disabled(!viewModel.canAdd)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.s)
                .background(.bar)
            }
            .errorAlert($viewModel.errorAlert)
            .task { focusedField = .kcal }
        }
        .presentationDetents([.large])
    }

    private func numberRow(
        _ title: String,
        text: Binding<String>,
        unit: String,
        field: QuickAddViewModel.Field,
        allowsDecimals: Bool
    ) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.s) {
            Text(title)
            HStack(spacing: Theme.Spacing.s) {
                TextField("0", text: text)
                    .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($focusedField, equals: field)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("\(title) in \(unit == "g" ? "grams" : "kilocalories")")
                Text(unit)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 36, alignment: .leading)
                    .accessibilityHidden(true)
            }
        }
        .font(.title3)
        .frame(minHeight: Theme.Size.primaryTapTarget)
    }

    private func add() {
        guard viewModel.canAdd else { return }
        if viewModel.add() {
            onLogged()
            dismiss()
        }
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return QuickAddSheet(nutrition: preview.services.nutrition, day: .now, onLogged: {})
        .preferredColorScheme(.dark)
}
#endif
