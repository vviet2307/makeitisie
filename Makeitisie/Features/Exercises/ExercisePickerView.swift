import MakeitisieCore
import SwiftUI

struct ExercisePickerSelection {
    let exercise: Exercise
    /// The state of the "also change the program" toggle; `false` when hidden.
    let alsoUpdateProgram: Bool
}

/// Sheet for choosing a library exercise (search, grouped by muscle) or
/// creating one. Optionally shows a toggle to apply the change to the program.
struct ExercisePickerView: View {
    let title: String
    let programToggleTitle: String?
    let onPick: (ExercisePickerSelection) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ExercisePickerViewModel
    @State private var alsoUpdateProgram = false
    @State private var isCreating = false

    init(
        services: AppServices,
        title: String,
        programToggleTitle: String? = nil,
        onPick: @escaping (ExercisePickerSelection) -> Void
    ) {
        self.title = title
        self.programToggleTitle = programToggleTitle
        self.onPick = onPick
        _viewModel = State(initialValue: ExercisePickerViewModel(repository: services.exercises))
    }

    var body: some View {
        NavigationStack {
            List {
                if let programToggleTitle {
                    Section {
                        Toggle(programToggleTitle, isOn: $alsoUpdateProgram)
                    } footer: {
                        Text("Off: only this workout changes.")
                    }
                }

                if viewModel.canCreateFromQuery {
                    Section {
                        Button {
                            isCreating = true
                        } label: {
                            Label("Create “\(viewModel.trimmedQuery)”", systemImage: "plus.circle.fill")
                                .frame(minHeight: Theme.Size.minimumTapTarget)
                        }
                    }
                }

                ForEach(viewModel.sections) { section in
                    Section(section.muscle.displayName) {
                        ForEach(section.exercises) { exercise in
                            Button {
                                pick(exercise)
                            } label: {
                                ExercisePickerRow(exercise: exercise)
                            }
                        }
                    }
                }
            }
            .overlay {
                if viewModel.sections.isEmpty, !viewModel.canCreateFromQuery {
                    if viewModel.trimmedQuery.isEmpty {
                        ContentUnavailableView {
                            Label("No exercises yet", systemImage: "dumbbell")
                        } description: {
                            Text("Create one with its muscle, equipment and type.")
                        } actions: {
                            Button("New exercise") { isCreating = true }
                                .buttonStyle(.compactPrimary)
                        }
                    } else {
                        ContentUnavailableView.search(text: viewModel.trimmedQuery)
                    }
                }
            }
            .searchable(
                text: $viewModel.query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search exercises"
            )
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isCreating = true
                    } label: {
                        Label("New exercise", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(isPresented: $isCreating) {
                NewExerciseView(initialName: viewModel.trimmedQuery) { draft in
                    if let exercise = viewModel.create(draft) {
                        pick(exercise)
                    }
                }
            }
            .errorAlert($viewModel.errorAlert)
            .onAppear { viewModel.load() }
        }
    }

    private func pick(_ exercise: Exercise) {
        onPick(ExercisePickerSelection(exercise: exercise, alsoUpdateProgram: alsoUpdateProgram))
        dismiss()
    }
}

private struct ExercisePickerRow: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text("\(exercise.equipment.displayName) · \(exercise.category.displayName)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Form for a new library exercise. The type sets default rest and reps.
struct NewExerciseView: View {
    let onCreate: (NewExerciseDraft) -> Void

    @State private var draft: NewExerciseDraft

    init(initialName: String, onCreate: @escaping (NewExerciseDraft) -> Void) {
        self.onCreate = onCreate
        _draft = State(initialValue: NewExerciseDraft(name: initialName))
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $draft.name)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
            }
            Section {
                Picker("Primary muscle", selection: $draft.primaryMuscle) {
                    ForEach(MuscleGroup.allCases) { muscle in
                        Text(muscle.displayName).tag(muscle)
                    }
                }
                Picker("Equipment", selection: $draft.equipment) {
                    ForEach(Equipment.allCases) { equipment in
                        Text(equipment.displayName).tag(equipment)
                    }
                }
                Picker("Type", selection: $draft.category) {
                    ForEach(ExerciseCategory.allCases) { category in
                        Text(category.displayName).tag(category)
                    }
                }
            } footer: {
                Text(categoryExplanation)
            }
        }
        .navigationTitle("New exercise")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") { onCreate(draft) }
                    .disabled(draft.trimmedName.isEmpty)
            }
        }
    }

    private var categoryExplanation: String {
        let reps = TrainingDefaults.repRange(for: draft.category).formatted
        switch draft.category {
        case .heavyCompound:
            return "Squats, presses, deadlifts, rows. Longest rest (about 2–4 min), \(reps) reps."
        case .accessoryCompound:
            return "Lunges, pulldowns, machine presses. Medium rest (about 1:30–3 min), \(reps) reps."
        case .isolation:
            return "Curls, raises, extensions. Short rest (about 1–2 min), \(reps) reps."
        }
    }
}
