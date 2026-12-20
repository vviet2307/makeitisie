import MakeitisieCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Sheet for importing a program from the Files app or pasted text, with a
/// preview before anything is saved.
struct ProgramImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ProgramImportViewModel
    @State private var isPickingFile = false

    init(services: AppServices) {
        _viewModel = State(initialValue: ProgramImportViewModel(services: services))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(isPreviewing ? "Preview" : "Import program")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if isPreviewing {
                        previewActions
                    }
                }
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.json, .plainText]) { result in
            switch result {
            case let .success(url):
                viewModel.previewFile(at: url)
            case let .failure(error):
                viewModel.fileSelectionFailed(error)
            }
        }
        .sensoryFeedback(.success, trigger: viewModel.copiedPromptCount)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }

    private var isPreviewing: Bool {
        if case .preview = viewModel.step { return true }
        return false
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.step {
        case .source:
            sourceForm
        case let .preview(preview):
            ImportPreviewList(
                preview: preview,
                makeActive: $viewModel.makeActive,
                defaults: viewModel.defaults,
                weightUnit: viewModel.weightUnit
            )
        }
    }

    private var sourceForm: some View {
        Form {
            if let problem = viewModel.problem {
                Section {
                    ImportProblemView(problem: problem)
                }
            }

            Section {
                Button {
                    isPickingFile = true
                } label: {
                    Label("Choose a JSON file", systemImage: "folder")
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
                }
            } header: {
                Text("From Files")
            }

            Section {
                TextEditor(text: $viewModel.pastedText)
                    .font(.system(.footnote, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .frame(minHeight: 180)
                    .overlay(alignment: .topLeading) {
                        if viewModel.pastedText.isEmpty {
                            Text("{ \"format\": \"makeitisie.program\", … }")
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .padding(.top, Theme.Spacing.xs)
                                .padding(.leading, Theme.Spacing.xxs)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel("Program JSON")
                HStack {
                    PasteButton(payloadType: String.self) { [viewModel] strings in
                        let text = strings.first
                        Task { @MainActor in viewModel.applyPastedText(text) }
                    }
                    .labelStyle(.titleAndIcon)
                    Spacer()
                    Button("Preview") {
                        viewModel.previewPastedText()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!viewModel.canPreviewPastedText)
                }
            } header: {
                Text("Paste JSON")
            } footer: {
                Text("Replies copied from an AI chat work too: surrounding text and code fences are ignored.")
            }

            Section {
                Button {
                    viewModel.copyAIPrompt()
                } label: {
                    Label("Copy AI prompt", systemImage: "sparkles")
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
                }
            } header: {
                Text("Design with AI")
            } footer: {
                Text("Paste the prompt into your AI assistant, describe your goals and schedule, then paste its reply above.")
            }
        }
    }

    private var previewActions: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Button("Import program") {
                if viewModel.confirmImport() {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                }
            }
            .buttonStyle(.primary)

            Button("Back") {
                viewModel.backToSource()
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.top, Theme.Spacing.s)
        .background(.bar)
    }
}

private struct ImportProblemView: View {
    let problem: ProgramImportViewModel.Problem

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Label(problem.title, systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.red)
            ForEach(Array(problem.details.enumerated()), id: \.offset) { _, detail in
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

/// What will be saved: days, exercises with resolved defaults, and how the
/// exercises map onto the existing library.
private struct ImportPreviewList: View {
    let preview: ProgramImportPreview
    @Binding var makeActive: Bool
    let defaults: TrainingDefaults
    let weightUnit: WeightUnit

    private var newExerciseKeys: Set<String> {
        Set(preview.newExerciseNames.map(ExerciseNameKey.make))
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(preview.document.name)
                        .font(.title2.bold())
                    Text("\(preview.dayCount) days · \(preview.exerciseSlotCount) exercises")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                if let notes = preview.document.notes {
                    Text(notes)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Toggle("Make this my active program", isOn: $makeActive)
                    .frame(minHeight: Theme.Size.minimumTapTarget)
            }

            Section {
                LabeledContent("Already in your library", value: "\(preview.matchedExerciseNames.count)")
                LabeledContent("New exercises", value: "\(preview.newExerciseNames.count)")
            } header: {
                Text("Exercise library")
            } footer: {
                Text("Exercises are matched by name, so existing history and progress carry over.")
            }

            ForEach(Array(preview.document.days.enumerated()), id: \.offset) { index, day in
                Section {
                    ForEach(Array(day.exercises.enumerated()), id: \.offset) { _, entry in
                        ImportExerciseRow(
                            entry: entry,
                            defaults: defaults,
                            weightUnit: weightUnit,
                            isNew: newExerciseKeys.contains(ExerciseNameKey.make(entry.name))
                        )
                    }
                } header: {
                    Text("Day \(index + 1) · \(day.name)")
                } footer: {
                    Text(day.resolvedMuscleGroups.displayList)
                }
            }
        }
    }
}

private struct ImportExerciseRow: View {
    let entry: ProgramDocument.ExerciseEntry
    let defaults: TrainingDefaults
    let weightUnit: WeightUnit
    let isNew: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.name)
                    .font(.body.weight(.semibold))
                if isNew {
                    TagView(text: "New", tint: .accentColor)
                }
                Spacer()
                Text("\(entry.sets) × \(entry.repRange.formatted)")
                    .monospacedDigit()
            }
            Text(details)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        let rest = entry.resolvedRestRange(using: defaults).formatted
        let increment = WeightFormatter.string(
            fromKilograms: entry.resolvedLoadIncrementKg(using: defaults),
            unit: weightUnit
        )
        return "Rest \(rest) · +\(increment) · \(entry.category.displayName)"
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return ProgramImportView(services: preview.services)
        .environment(preview.services)
}
#endif
