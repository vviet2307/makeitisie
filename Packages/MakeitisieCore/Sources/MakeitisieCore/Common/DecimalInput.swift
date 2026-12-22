import Foundation

/// Reads numbers typed on the decimal pad.
public enum DecimalInput {
    /// Digits with at most one "." or "," as the decimal separator. Empty or
    /// unreadable text is `nil`.
    public static func number(from text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty,
              normalized.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              normalized.filter({ $0 == "." }).count <= 1,
              let value = Double(normalized), value.isFinite else { return nil }
        return value
    }
}
