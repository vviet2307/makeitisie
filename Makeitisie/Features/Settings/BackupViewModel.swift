import Foundation
import MakeitisieCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The backup file for the system's save dialog.
struct BackupFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Saves a backup to a file, and opens one to restore after a confirmation.
@MainActor
@Observable
final class BackupViewModel {
    private(set) var lastBackupAt: Date?
    /// Bumped after each saved backup, for the success haptic.
    private(set) var savedCount = 0
    private(set) var file: BackupFile?
    var isSaving = false
    var isChoosingFile = false
    /// A readable backup waiting for the "replace everything" confirmation.
    var pendingRestore = PresentedItem<BackupDocument>()
    var errorAlert = ErrorAlert()

    private let backup: BackupService
    private let restore: RestoreCoordinator

    init(services: AppServices) {
        backup = services.backup
        restore = services.restore
    }

    func load() {
        lastBackupAt = backup.lastBackupAt
    }

    /// "Makeitisie 2026-12-21"
    static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "Makeitisie %04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func startBackup() {
        do {
            file = BackupFile(data: try backup.makeBackup())
            isSaving = true
        } catch {
            errorAlert.show(error)
        }
    }

    func backupFinished(_ result: Result<URL, any Error>) {
        file = nil
        switch result {
        case .success:
            backup.recordBackup()
            savedCount += 1
            load()
        case let .failure(error):
            show(error)
        }
    }

    func fileChosen(_ result: Result<URL, any Error>) {
        do {
            pendingRestore.present(try Self.read(try result.get()))
        } catch {
            show(error)
        }
    }

    func confirmRestore(_ document: BackupDocument) {
        // Outlives this screen, which leaves the display during the restore.
        Task { [restore] in await restore.restore(document) }
    }

    /// Closing the file dialog isn't a problem worth an alert.
    private func show(_ error: any Error) {
        if let error = error as? CocoaError, error.code == .userCancelled { return }
        errorAlert.show(error)
    }

    private static func read(_ url: URL) throws -> BackupDocument {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > BackupCodec.maximumByteCount {
            throw BackupError.tooLarge
        }
        return try BackupCodec.decode(try Data(contentsOf: url))
    }
}
