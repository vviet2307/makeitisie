import Foundation

/// Compact text for sets, as shown in "last time" lines and summaries.
public enum PerformedSetFormatter {
    /// "62.5 kg × 8", or "12 reps" for an unloaded set.
    public static func string(for set: PerformedSet, unit: WeightUnit, locale: Locale = .current) -> String {
        guard set.weightKg > 0 else { return "\(set.reps) reps" }
        return "\(WeightFormatter.string(fromKilograms: set.weightKg, unit: unit, locale: locale)) × \(set.reps)"
    }

    /// "60 kg × 10, 10, 9" when every set used the same weight,
    /// "60 kg × 10 · 62.5 kg × 8" otherwise, "10, 10, 9 reps" when unloaded.
    public static func summary(of sets: [PerformedSet], unit: WeightUnit, locale: Locale = .current) -> String {
        guard let first = sets.first else { return "" }
        let reps = sets.map { String($0.reps) }.joined(separator: ", ")
        let sameWeight = sets.allSatisfy {
            WeightFormatter.value(fromKilograms: $0.weightKg, unit: unit)
                == WeightFormatter.value(fromKilograms: first.weightKg, unit: unit)
        }
        guard sameWeight else {
            return sets.map { string(for: $0, unit: unit, locale: locale) }.joined(separator: " · ")
        }
        guard first.weightKg > 0 else { return "\(reps) reps" }
        return "\(WeightFormatter.string(fromKilograms: first.weightKg, unit: unit, locale: locale)) × \(reps)"
    }
}
