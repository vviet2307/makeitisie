import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A program as a `.json` file for the share sheet (Files, AirDrop, Mail, an AI chat app...).
///
/// Shared as a real file with a readable name rather than raw data, so the
/// receiving app shows "Upper-Lower 4-Day.json" instead of an anonymous blob.
struct ProgramExportFile: Transferable, Sendable {
    let fileName: String
    let data: Data

    init(programName: String, data: Data) {
        self.fileName = Self.fileName(for: programName)
        self.data = data
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            SentTransferredFile(try file.writeTemporaryFile())
        }
    }

    var jsonText: String {
        String(decoding: data, as: UTF8.self)
    }

    private func writeTemporaryFile() throws -> URL {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appending(path: "ProgramExports", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: fileName, directoryHint: .notDirectory)
        try data.write(to: url, options: .atomic)
        return url
    }

    /// "Upper/Lower 4-Day" → "Upper-Lower 4-Day.json"
    static func fileName(for programName: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        let cleaned = programName
            .components(separatedBy: forbidden)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".-")))
        let base = cleaned.isEmpty ? "Program" : String(cleaned.prefix(60))
        return "\(base).json"
    }
}
