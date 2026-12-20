import Foundation
import MakeitisieCore
import Observation
import UIKit

/// Import flow: pick a file or paste text → preview → save.
@MainActor
@Observable
final class ProgramImportViewModel {
    enum Step {
        case source
        case preview(ProgramImportPreview)
    }

    /// An import problem shown inline on the source step.
    struct Problem: Equatable {
        let title: String
        let details: [String]
    }

    var pastedText = ""
    var makeActive = true
    private(set) var step: Step = .source
    private(set) var problem: Problem?
    private(set) var defaults = TrainingDefaults.evidenceBased
    private(set) var weightUnit: WeightUnit = .kg
    /// Incremented after the AI prompt is copied; drives haptics.
    private(set) var copiedPromptCount = 0
    var errorAlert = ErrorAlert()

    private let transfer: ProgramTransferService
    private let settings: SettingsRepository

    init(services: AppServices) {
        self.transfer = services.programTransfer
        self.settings = services.settings
    }

    var canPreviewPastedText: Bool {
        !pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func load() {
        do {
            let userSettings = try settings.current()
            defaults = userSettings.trainingDefaults
            weightUnit = userSettings.weightUnit
        } catch {
            errorAlert.show(error)
        }
    }

    // MARK: - Sources

    func previewPastedText() {
        decodeAndPreview { try ProgramDocumentCodec.decode(text: pastedText) }
    }

    func applyPastedText(_ text: String?) {
        guard let text, !text.isEmpty else { return }
        pastedText = text
        problem = nil
    }

    func previewFile(at url: URL) {
        decodeAndPreview { try Self.readProgramFile(at: url) }
    }

    func fileSelectionFailed(_ error: any Error) {
        problem = Problem(title: "Couldn't open the file.", details: [error.localizedDescription])
    }

    func copyAIPrompt() {
        UIPasteboard.general.string = ProgramFormatGuide.aiPrompt
        copiedPromptCount += 1
    }

    // MARK: - Preview

    func backToSource() {
        step = .source
    }

    /// Saves the previewed program. Returns `true` on success.
    func confirmImport() -> Bool {
        guard case let .preview(preview) = step else { return false }
        do {
            try transfer.importProgram(preview.document, makeActive: makeActive)
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    // MARK: - Private

    private func decodeAndPreview(_ decode: () throws -> ProgramDocument) {
        do {
            let document = try decode()
            let preview = try transfer.preview(document)
            step = .preview(preview)
            problem = nil
        } catch let error as ProgramTransferError {
            problem = Problem(
                title: error.errorDescription ?? "This program can't be imported.",
                details: Self.details(for: error)
            )
        } catch {
            problem = Problem(title: "This program can't be imported.", details: [error.localizedDescription])
        }
    }

    private static func details(for error: ProgramTransferError) -> [String] {
        switch error {
        case let .validationFailed(issues):
            issues.map(\.description)
        default:
            error.recoverySuggestion.map { [$0] } ?? []
        }
    }

    private static func readProgramFile(at url: URL) throws -> ProgramDocument {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > ProgramDocumentCodec.maximumByteCount {
            throw ProgramTransferError.tooLarge(byteCount: size, limit: ProgramDocumentCodec.maximumByteCount)
        }
        let data = try Data(contentsOf: url)
        // Files saved from chats are often .txt with Markdown around the JSON,
        // so fall back to the tolerant text decoder when plain decoding fails.
        do {
            return try ProgramDocumentCodec.decode(data)
        } catch ProgramTransferError.invalidJSON {
            return try ProgramDocumentCodec.decode(text: String(decoding: data, as: UTF8.self))
        }
    }
}
