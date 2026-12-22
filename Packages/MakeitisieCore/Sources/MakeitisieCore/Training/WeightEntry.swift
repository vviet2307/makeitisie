import Foundation

/// A set weight typed instead of stepped, e.g. "82,5" in the display unit.
public enum WeightEntry {
    /// The weight in kilograms, or `nil` when the text isn't a weight the
    /// app can log.
    public static func kilograms(from text: String, unit: WeightUnit) -> Double? {
        guard let value = DecimalInput.number(from: text) else { return nil }
        let kilograms = unit.toKilograms(value)
        guard (0...WeightStepper.maximumKilograms).contains(kilograms) else { return nil }
        return kilograms
    }

    /// What the field starts with: the current weight without its unit, or
    /// nothing at 0 so there is no zero to delete first.
    public static func text(fromKilograms kilograms: Double, unit: WeightUnit, locale: Locale = .current) -> String {
        guard kilograms > 0 else { return "" }
        return WeightFormatter.string(fromKilograms: kilograms, unit: unit, includeUnit: false, locale: locale)
    }
}
