import SwiftUI

/// All programs, with activation, deletion and import. Pushed from the
/// Workout tab.
struct ProgramListView: View {
    private let services: AppServices
    @State private var viewModel: ProgramListViewModel
    @State private var isImporting = false
    @State private var programPendingDeletion: Program?
    @State private var isConfirmingDeletion = false

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: ProgramListViewModel(repository: services.programs))
    }

    var body: some View {
        List {
            ForEach(viewModel.programs) { program in
                NavigationLink(value: program) {
                    ProgramRow(program: program)
                }
                .swipeActions(edge: .leading) {
                    if !program.isActive {
                        Button {
                            viewModel.activate(program)
                        } label: {
                            Label("Make active", systemImage: "checkmark.circle")
                        }
                        .tint(.accentColor)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        programPendingDeletion = program
                        isConfirmingDeletion = true
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .overlay {
            if viewModel.hasLoaded && viewModel.programs.isEmpty {
                ContentUnavailableView {
                    Label("No programs", systemImage: "list.bullet.rectangle.portrait")
                } description: {
                    Text("Import a program file, or paste one designed with an AI assistant.")
                } actions: {
                    Button("Import program") { isImporting = true }
                        .buttonStyle(.compactPrimary)
                }
            }
        }
        .navigationTitle("Programs")
        .navigationDestination(for: Program.self) { program in
            ProgramDetailView(program: program, services: services)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isImporting = true
                } label: {
                    Label("Import", systemImage: "square.and.arrow.down")
                }
            }
        }
        .sheet(isPresented: $isImporting, onDismiss: { viewModel.load() }) {
            ProgramImportView(services: services)
        }
        .confirmationDialog(
            "Delete \(programPendingDeletion?.name ?? "program")?",
            isPresented: $isConfirmingDeletion,
            titleVisibility: .visible,
            presenting: programPendingDeletion
        ) { program in
            Button("Delete program", role: .destructive) {
                viewModel.delete(program)
            }
        } message: { _ in
            Text("Its days and planned exercises are removed. Your workout history is kept.")
        }
        .haptic(.success, trigger: viewModel.activationCount)
        .haptic(.delete, trigger: viewModel.deletedCount)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }
}

private struct ProgramRow: View {
    let program: Program

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack {
                Text(program.name)
                    .font(.headline)
                if program.isActive {
                    TagView(text: "Active", systemImage: "checkmark", tint: .accentColor)
                }
            }
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .frame(minHeight: Theme.Size.minimumTapTarget)
        .accessibilityElement(children: .combine)
    }

    private var summary: String {
        let days = program.days.count
        let exercises = program.exerciseCount
        return "\(days) \(days == 1 ? "day" : "days") · \(exercises) \(exercises == 1 ? "exercise" : "exercises")"
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        ProgramListView(services: preview.services)
    }
    .environment(preview.services)
}
#endif
