import SwiftUI

/// Drag to reorder the workout's exercises. Applied on Done, optionally to the
/// program as well.
struct ReorderExercisesView: View {
    let viewModel: ActiveWorkoutViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var order: [SessionExercise]
    @State private var alsoUpdateProgram = false

    init(viewModel: ActiveWorkoutViewModel) {
        self.viewModel = viewModel
        _order = State(initialValue: viewModel.exercises)
    }

    var body: some View {
        NavigationStack {
            List {
                if viewModel.hasProgramDay {
                    Section {
                        Toggle("Save this order to the program", isOn: $alsoUpdateProgram)
                    } footer: {
                        Text("Off: only this workout changes.")
                    }
                }
                Section {
                    ForEach(order) { sessionExercise in
                        Text(sessionExercise.exercise?.name ?? "Exercise")
                            .frame(minHeight: Theme.Size.minimumTapTarget)
                    }
                    .onMove { source, destination in
                        order.move(fromOffsets: source, toOffset: destination)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        viewModel.setExerciseOrder(order, alsoUpdateProgram: alsoUpdateProgram)
                        dismiss()
                    }
                }
            }
        }
    }
}
