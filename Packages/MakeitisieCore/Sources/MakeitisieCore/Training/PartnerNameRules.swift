import Foundation

/// Duo partner names: a name only, short enough for "Alex's set · 0:42" on
/// the Lock Screen.
public enum PartnerNameRules {
    public static let lengthLimit = 1...20

    /// Trims the ends and collapses inner runs of whitespace.
    public static func normalized(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The normalized name, or `nil` when it is empty or too long.
    public static func validated(_ raw: String) -> String? {
        let name = normalized(raw)
        return lengthLimit.contains(name.count) ? name : nil
    }

    public static var requirement: String {
        "Enter a name of \(lengthLimit.lowerBound)–\(lengthLimit.upperBound) characters."
    }
}
