import Foundation

/// Everything that can go wrong when reading a program file, phrased for the
/// import screen.
public enum ProgramTransferError: Error, Equatable, Sendable {
    case empty
    case tooLarge(byteCount: Int, limit: Int)
    case invalidJSON(detail: String)
    case unrecognizedFormat
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case schemaMismatch(path: String, message: String)
    case validationFailed([ProgramValidationIssue])
}

extension ProgramTransferError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .empty:
            "The file is empty."
        case let .tooLarge(byteCount, limit):
            "The file is too large (\(byteCount / 1024) KB). Program files must be under \(limit / 1024) KB."
        case .invalidJSON:
            "This isn't valid JSON."
        case .unrecognizedFormat:
            "This doesn't look like a Makeitisie program."
        case let .unsupportedSchemaVersion(found, supported):
            "This program uses format version \(found), but this app reads up to version \(supported)."
        case let .schemaMismatch(path, message):
            path.isEmpty ? message : "Problem at \(path): \(message)"
        case let .validationFailed(issues):
            issues.count == 1 ? "The program has 1 problem." : "The program has \(issues.count) problems."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .empty, .tooLarge:
            nil
        case let .invalidJSON(detail):
            detail
        case .unrecognizedFormat:
            "Program files contain \"format\": \"\(ProgramDocument.formatIdentifier)\" "
                + "and \"schemaVersion\": \(ProgramDocument.currentSchemaVersion)."
        case .unsupportedSchemaVersion:
            "Update the app to import this program."
        case .schemaMismatch:
            "Check the field against the program format documentation."
        case let .validationFailed(issues):
            issues.map(\.description).joined(separator: "\n")
        }
    }
}
