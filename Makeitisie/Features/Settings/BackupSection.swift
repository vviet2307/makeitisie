import MakeitisieCore
import SwiftUI

/// Settings → Backup: save everything to a file, or replace everything with
/// one.
struct BackupSection: View {
    @State private var viewModel: BackupViewModel

    init(services: AppServices) {
        _viewModel = State(initialValue: BackupViewModel(services: services))
    }

    var body: some View {
        Section {
            Button {
                viewModel.startBackup()
            } label: {
                Label("Back up now", systemImage: "square.and.arrow.up")
            }
            .frame(minHeight: Theme.Size.minimumTapTarget)
            .fileExporter(
                isPresented: $viewModel.isSaving,
                document: viewModel.file,
                contentType: .json,
                defaultFilename: BackupViewModel.fileName(for: .now)
            ) { result in
                viewModel.backupFinished(result)
            }

            RestoreBackupButton(viewModel: viewModel, title: "Restore a backup")
                .frame(minHeight: Theme.Size.minimumTapTarget)

            LabeledContent("Last backup") {
                if let date = viewModel.lastBackupAt {
                    Text(date, format: .dateTime.day().month(.abbreviated).year())
                } else {
                    Text("Never")
                }
            }
        } header: {
            Text("Backup")
        } footer: {
            Text("One file with your workouts, cardio, food, weigh-ins, programs and settings. Keep it somewhere other than this iPhone, like iCloud Drive: deleting the app deletes its data. The file isn't encrypted.")
        }
        .haptic(.success, trigger: viewModel.savedCount)
        .onAppear { viewModel.load() }
    }
}

/// Opens a backup file, says what is in it, and restores it once confirmed.
/// Shows its own errors, so it works in Settings and in the welcome screen.
struct RestoreBackupButton: View {
    @Bindable var viewModel: BackupViewModel
    let title: String

    var body: some View {
        Button {
            viewModel.isChoosingFile = true
        } label: {
            Label(title, systemImage: "clock.arrow.circlepath")
        }
        .fileImporter(isPresented: $viewModel.isChoosingFile, allowedContentTypes: [.json]) { result in
            viewModel.fileChosen(result)
        }
        .confirmationDialog(
            "Replace everything on this iPhone?",
            isPresented: $viewModel.pendingRestore.isPresented,
            titleVisibility: .visible,
            presenting: viewModel.pendingRestore.item
        ) { document in
            Button("Replace with this backup", role: .destructive) {
                viewModel.confirmRestore(document)
            }
            Button("Cancel", role: .cancel) {}
        } message: { document in
            Text("Backup from \(document.createdAt.formatted(date: .long, time: .shortened)): \(document.contentsDescription). What's in the app now is deleted and can't be brought back unless you back it up first.")
        }
        .errorAlert($viewModel.errorAlert)
    }
}
