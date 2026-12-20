import Foundation

/// Decodes a `String`-backed enum and, on failure, reports the allowed values.
///
/// The default `RawRepresentable` decoding only says "Cannot initialize X from
/// invalid String value". When a program file was written by hand or by an AI,
/// listing the allowed values makes the import error actionable.
enum StrictEnumDecoding {
    static func decode<Value>(_ type: Value.Type, from decoder: any Decoder) throws -> Value
    where Value: RawRepresentable & CaseIterable, Value.RawValue == String {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        if let value = Value(rawValue: rawValue) {
            return value
        }
        let allowed = Value.allCases.map(\.rawValue).joined(separator: ", ")
        throw DecodingError.dataCorruptedError(
            in: container,
            debugDescription: "Unknown value \"\(rawValue)\". Allowed values: \(allowed)."
        )
    }
}
