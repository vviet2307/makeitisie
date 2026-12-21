import MakeitisieCore
import SwiftUI

/// A program's days and exercises, with activation, export and a link to the
/// editor.
struct ProgramDetailView: View {
    @State private var viewModel: ProgramDetailViewModel

    init(program: Program, services: AppServices) {
        _viewModel = State(initialValue: ProgramDetailViewModel(program: program, services: services))
    }

    private var program: Program { viewModel.program }

    var body: some View {
        List {
            Section {
                if let notes = program.notes {
                    Text(notes)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if program.isActive {
                    Label("Active program", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                } else {
                    Button {
                        viewModel.makeActive()
                    } label: {
                        Label("Make this my active program", systemImage: "checkmark.circle")
                    }
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                }
            }

            if program.orderedDays.isEmpty {
                Section {
                    EmptyRowText("No days yet. Tap Edit to add the days you rotate through.")
                }
            }

            ForEach(Array(program.orderedDays.enumerated()), id: \.element.persistentModelID) { index, day in
                Section {
                    if day.orderedExercises.isEmpty {
                        EmptyRowText("No exercises on this day yet. Tap Edit to add some.")
                    }
                    ForEach(day.orderedExercises) { planned in
                        PlannedExerciseRow(planned: planned, incrementText: viewModel.incrementText(for: planned))
                    }
                } header: {
                    Text("Day \(index + 1) · \(day.name)")
                } footer: {
                    if !day.muscleGroups.isEmpty {
                        Text(day.muscleGroups.displayList)
                    }
                }
            }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: ProgramEditorDestination(program: program)) {
                    Label("Edit", systemImage: "pencil")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let exportFile = viewModel.exportFile {
                    Menu {
                        ShareLink(
                            item: exportFile,
                            preview: SharePreview(exportFile.fileName, image: Image(systemName: "doc.text"))
                        ) {
                            Label("Share JSON file", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            viewModel.copyJSONToPasteboard()
                        } label: {
                            Label("Copy JSON", systemImage: "doc.on.doc")
                        }
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .haptic(.success, trigger: viewModel.feedbackCount)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }
}

private struct PlannedExerciseRow: View {
    let planned: PlannedExercise
    let incrementText: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            AdaptiveStack(verticalAlignment: .firstTextBaseline) {
                Text(planned.exercise?.name ?? "Unknown exercise")
                    .font(.body.weight(.semibold))
                Spacer(minLength: Theme.Spacing.xs)
                Text("\(planned.targetSets) × \(planned.repRange.formatted)")
                    .font(.body)
                    .monospacedDigit()
            }
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                Label(planned.restRange.formatted, systemImage: "timer")
                Text(incrementText)
                if let category = planned.exercise?.category {
                    Text(category.displayName)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    let program = try? preview.services.programs.activeProgram()
    return NavigationStack {
        if let program {
            ProgramDetailView(program: program, services: preview.services)
        }
    }
    .environment(preview.services)
}
#endif
