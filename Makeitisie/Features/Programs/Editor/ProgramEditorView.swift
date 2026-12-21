import MakeitisieCore
import SwiftUI

/// Navigation value for the program editor. Registered on the Workout tab's
/// navigation stack, so any screen in it can open the editor.
struct ProgramEditorDestination: Hashable {
    let program: Program
}

/// Edit a program: name, notes, and the rotation of days.
struct ProgramEditorView: View {
    private enum Field {
        case name
        case notes
    }

    private let services: AppServices
    @State private var viewModel: ProgramEditorViewModel
    @State private var isAddingDay = false
    @State private var newDayName = ""
    @State private var dayDeletion = PresentedItem<ProgramDay>()
    @FocusState private var focusedField: Field?

    init(program: Program, services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: ProgramEditorViewModel(program: program, services: services))
    }

    var body: some View {
        List {
            Section("Name") {
                TextField("Program name", text: $viewModel.name)
                    .focused($focusedField, equals: .name)
                    .submitLabel(.done)
                    .onSubmit { viewModel.commitName() }
            }

            Section("Notes") {
                TextField("Optional", text: $viewModel.notes, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($focusedField, equals: .notes)
            }

            Section {
                if viewModel.days.isEmpty {
                    EmptyRowText("No days yet. Add the first one below.")
                }
                ForEach(viewModel.days) { day in
                    NavigationLink {
                        ProgramDayEditorView(day: day, services: services)
                    } label: {
                        ProgramDayRow(day: day, isNext: viewModel.isNextDay(day))
                    }
                }
                .onMove { source, destination in
                    viewModel.moveDays(fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    let days = viewModel.days
                    if let index = offsets.first, days.indices.contains(index) {
                        dayDeletion.present(days[index])
                    }
                }

                Button {
                    newDayName = ""
                    isAddingDay = true
                } label: {
                    Label("Add day", systemImage: "plus")
                }
            } header: {
                Text("Days")
            } footer: {
                Text("Days rotate in this order; finishing a workout moves to the next one. Tap Edit to reorder.")
            }
        }
        .navigationTitle("Edit program")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditButton()
        }
        .onChange(of: focusedField) { previous, _ in
            switch previous {
            case .name: viewModel.commitName()
            case .notes: viewModel.commitNotes()
            case nil: break
            }
        }
        .onDisappear {
            viewModel.commitName()
            viewModel.commitNotes()
        }
        .alert("New day", isPresented: $isAddingDay) {
            TextField("Day name", text: $newDayName)
            Button("Add") { viewModel.addDay(named: newDayName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("For example “Push” or “Upper C”.")
        }
        .confirmationDialog(
            "Delete day?",
            isPresented: $dayDeletion.isPresented,
            titleVisibility: .visible,
            presenting: dayDeletion.item
        ) { day in
            Button("Delete \(day.name)", role: .destructive) { viewModel.delete(day) }
            Button("Cancel", role: .cancel) {}
        } message: { day in
            Text("Its \(day.exercises.count) exercises are removed from the program. Past workouts are kept.")
        }
        .haptic(.delete, trigger: viewModel.deletedCount)
        .errorAlert($viewModel.errorAlert)
    }
}

private struct ProgramDayRow: View {
    let day: ProgramDay
    let isNext: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Theme.Spacing.xs) {
                Text(day.name)
                    .font(.body.weight(.semibold))
                if isNext {
                    TagView(text: "Next", tint: .accentColor)
                }
            }
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let count = day.exercises.count == 1 ? "1 exercise" : "\(day.exercises.count) exercises"
        return day.muscleGroups.isEmpty ? count : "\(count) · \(day.muscleGroups.displayList)"
    }
}

/// Edit one day: name, exercises (add, remove, reorder) and whether it's next.
struct ProgramDayEditorView: View {
    private let services: AppServices
    @State private var viewModel: ProgramDayEditorViewModel
    @State private var isPicking = false
    @FocusState private var isNameFocused: Bool

    init(day: ProgramDay, services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: ProgramDayEditorViewModel(day: day, services: services))
    }

    var body: some View {
        List {
            Section("Name") {
                TextField("Day name", text: $viewModel.name)
                    .focused($isNameFocused)
                    .submitLabel(.done)
                    .onSubmit { viewModel.commitName() }
            }

            Section {
                if viewModel.exercises.isEmpty {
                    EmptyRowText("No exercises yet. Add the first one below.")
                }
                ForEach(viewModel.exercises) { planned in
                    NavigationLink {
                        PlannedExerciseEditorView(planned: planned, services: services)
                    } label: {
                        PlannedExerciseSummaryRow(planned: planned)
                    }
                }
                .onMove { source, destination in
                    viewModel.moveExercises(fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    viewModel.deleteExercises(atOffsets: offsets)
                }

                Button {
                    isPicking = true
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
            } header: {
                Text("Exercises")
            } footer: {
                if !viewModel.day.muscleGroups.isEmpty {
                    Text("Focus: \(viewModel.day.muscleGroups.displayList)")
                }
            }

            if !viewModel.isNextDay {
                Section {
                    Button {
                        viewModel.makeNextDay()
                    } label: {
                        Label("Train this day next", systemImage: "forward.end")
                    }
                }
            }
        }
        .navigationTitle(viewModel.day.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            EditButton()
        }
        .onChange(of: isNameFocused) { wasFocused, _ in
            if wasFocused { viewModel.commitName() }
        }
        .onDisappear { viewModel.commitName() }
        .sheet(isPresented: $isPicking) {
            ExercisePickerView(services: services, title: "Add exercise") { selection in
                viewModel.add(selection.exercise)
            }
        }
        .haptic(.delete, trigger: viewModel.deletedCount)
        .errorAlert($viewModel.errorAlert)
    }
}

private struct PlannedExerciseSummaryRow: View {
    let planned: PlannedExercise

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(planned.exercise?.name ?? "Unknown exercise")
                .font(.body.weight(.semibold))
            HStack(spacing: Theme.Spacing.xs) {
                Text("\(planned.targetSets) × \(planned.repRange.formatted)")
                    .monospacedDigit()
                Label(planned.restRange.formatted, systemImage: "timer")
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Edit one planned exercise: sets, rep range, rest range and load increment.
struct PlannedExerciseEditorView: View {
    private typealias Limits = ProgramDocumentValidator.Limits

    private let services: AppServices
    @State private var viewModel: PlannedExerciseEditorViewModel
    @State private var isReplacing = false

    init(planned: PlannedExercise, services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: PlannedExerciseEditorViewModel(planned: planned, services: services))
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Exercise", value: viewModel.exerciseName)
                if let exercise = viewModel.planned.exercise {
                    LabeledContent("Type", value: exercise.category.displayName)
                    LabeledContent("Primary muscle", value: exercise.primaryMuscle.displayName)
                }
                Button {
                    isReplacing = true
                } label: {
                    Label("Replace exercise", systemImage: "arrow.left.arrow.right")
                }
            }

            Section("Sets and reps") {
                Stepper(value: $viewModel.sets, in: Limits.sets) {
                    LabeledContent("Sets", value: "\(viewModel.sets)")
                }
                Stepper(value: $viewModel.repMin, in: Limits.reps.lowerBound...viewModel.repMax) {
                    LabeledContent("Minimum reps", value: "\(viewModel.repMin)")
                }
                Stepper(value: $viewModel.repMax, in: viewModel.repMin...Limits.reps.upperBound) {
                    LabeledContent("Maximum reps", value: "\(viewModel.repMax)")
                }
            }

            Section {
                Stepper(
                    value: $viewModel.restMin,
                    in: Limits.restSeconds.lowerBound...viewModel.restTarget,
                    step: PlannedExerciseEditorViewModel.restStepSeconds
                ) {
                    LabeledContent("Minimum", value: DurationFormatting.clock(viewModel.restMin))
                }
                Stepper(
                    value: $viewModel.restTarget,
                    in: viewModel.restMin...viewModel.restMax,
                    step: PlannedExerciseEditorViewModel.restStepSeconds
                ) {
                    LabeledContent("Timer target", value: DurationFormatting.clock(viewModel.restTarget))
                }
                Stepper(
                    value: $viewModel.restMax,
                    in: viewModel.restTarget...Limits.restSeconds.upperBound,
                    step: PlannedExerciseEditorViewModel.restStepSeconds
                ) {
                    LabeledContent("Maximum", value: DurationFormatting.clock(viewModel.restMax))
                }
                Button("Reset to recommended") {
                    viewModel.resetRestToDefault()
                }
            } header: {
                Text("Rest")
            } footer: {
                Text("The timer counts down to the target. Rest shows red before the minimum, green inside the range and orange after the maximum.")
            }

            Section {
                Picker("Load increment", selection: $viewModel.increment) {
                    ForEach(viewModel.weightUnit.incrementOptions, id: \.self) { option in
                        Text(viewModel.incrementLabel(option)).tag(option)
                    }
                }
            } header: {
                Text("Progression")
            } footer: {
                Text("How much weight to add when you progress.")
            }
        }
        .monospacedDigit()
        .navigationTitle(viewModel.exerciseName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isReplacing) {
            ExercisePickerView(services: services, title: "Replace \(viewModel.exerciseName)") { selection in
                viewModel.replaceExercise(with: selection.exercise)
            }
        }
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }
}
