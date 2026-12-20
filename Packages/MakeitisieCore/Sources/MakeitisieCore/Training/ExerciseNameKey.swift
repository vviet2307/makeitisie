import Foundation

/// Canonical key used to match exercises by name across programs and imports,
/// so "Bench  press" and "bench press" share one history.
public enum ExerciseNameKey {
    public static func make(_ name: String) -> String {
        name
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
