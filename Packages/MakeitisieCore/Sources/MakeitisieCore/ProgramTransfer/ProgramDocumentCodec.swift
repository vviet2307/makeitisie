import Foundation

/// Reads and writes `ProgramDocument` JSON, including version checks,
/// friendly error mapping and semantic validation.
public enum ProgramDocumentCodec {
    public static let maximumByteCount = 512 * 1024

    /// Minimal envelope read before the full decode, so version problems are
    /// reported as such instead of as confusing field errors.
    private struct Header: Decodable {
        let format: String?
        let schemaVersion: Int?
    }

    /// Decodes, normalizes and validates a program file.
    /// - Throws: `ProgramTransferError`.
    public static func decode(_ data: Data) throws -> ProgramDocument {
        guard !data.isEmpty else { throw ProgramTransferError.empty }
        guard data.count <= maximumByteCount else {
            throw ProgramTransferError.tooLarge(byteCount: data.count, limit: maximumByteCount)
        }
        try ensureWellFormedJSON(data)

        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data),
              header.format == ProgramDocument.formatIdentifier else {
            throw ProgramTransferError.unrecognizedFormat
        }
        guard let version = header.schemaVersion else {
            throw ProgramTransferError.schemaMismatch(path: "schemaVersion", message: "Missing required field.")
        }
        guard version >= 1 else {
            throw ProgramTransferError.schemaMismatch(path: "schemaVersion", message: "Must be 1 or higher.")
        }
        guard version <= ProgramDocument.currentSchemaVersion else {
            throw ProgramTransferError.unsupportedSchemaVersion(
                found: version,
                supported: ProgramDocument.currentSchemaVersion
            )
        }

        // Only version 1 exists. When v2 ships, decode older versions into
        // their own types here and migrate them to the current document.
        let document: ProgramDocument
        do {
            document = try decoder.decode(ProgramDocument.self, from: data)
        } catch let error as DecodingError {
            throw mapped(error)
        }

        let normalized = document.normalized()
        let issues = ProgramDocumentValidator.validate(normalized)
        guard issues.isEmpty else { throw ProgramTransferError.validationFailed(issues) }
        return normalized
    }

    /// Decodes text pasted by the user, tolerating Markdown fences, surrounding
    /// prose and typographic quotes.
    /// - Throws: `ProgramTransferError`.
    public static func decode(text: String) throws -> ProgramDocument {
        let candidate = PastedJSONSanitizer.extractJSON(from: text)
        do {
            return try decode(Data(candidate.utf8))
        } catch let error as ProgramTransferError {
            guard case .invalidJSON = error,
                  PastedJSONSanitizer.containsTypographicQuotes(candidate) else {
                throw error
            }
            let repaired = PastedJSONSanitizer.replacingTypographicQuotes(in: candidate)
            return try decode(Data(repaired.utf8))
        }
    }

    /// Pretty-printed JSON. Keys are sorted so the same program always
    /// produces byte-identical output (stable diffs, same result on every platform).
    public static func encode(_ document: ProgramDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(document)
    }

    // MARK: - Error mapping

    private static func ensureWellFormedJSON(_ data: Data) throws {
        do {
            _ = try JSONSerialization.jsonObject(with: data)
        } catch {
            let nsError = error as NSError
            let detail = (nsError.userInfo[NSDebugDescriptionErrorKey] as? String)
                ?? nsError.localizedDescription
            throw ProgramTransferError.invalidJSON(detail: detail)
        }
    }

    private static func mapped(_ error: DecodingError) -> ProgramTransferError {
        switch error {
        case let .keyNotFound(key, context):
            let path = pathString(context.codingPath + [key])
            return .schemaMismatch(path: path, message: "Missing required field.")
        case let .valueNotFound(type, context):
            return .schemaMismatch(
                path: pathString(context.codingPath),
                message: "Expected \(typeDescription(type)), found null."
            )
        case let .typeMismatch(type, context):
            return .schemaMismatch(
                path: pathString(context.codingPath),
                message: "Expected \(typeDescription(type))."
            )
        case let .dataCorrupted(context):
            return .schemaMismatch(path: pathString(context.codingPath), message: context.debugDescription)
        @unknown default:
            return .schemaMismatch(path: "", message: "The file doesn't match the program format.")
        }
    }

    /// `[days, 0, exercises, 2, name]` → `days[0].exercises[2].name`
    private static func pathString(_ codingPath: [any CodingKey]) -> String {
        codingPath.reduce(into: "") { result, key in
            if let index = key.intValue {
                result += "[\(index)]"
            } else {
                result += result.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
    }

    private static func typeDescription(_ type: Any.Type) -> String {
        switch type {
        case is String.Type: "text"
        case is Int.Type: "a whole number"
        case is Double.Type: "a number"
        case is Bool.Type: "true or false"
        default: "\(type)"
        }
    }
}
