import Foundation

/// Display unit for weights. All weights are stored in kilograms; this enum
/// converts only at the UI boundary so history never depends on the setting.
public enum WeightUnit: String, CaseIterable, Codable, Sendable, Identifiable {
    case kg
    case lb

    public static let poundsPerKilogram = 2.204_622_621_85

    public var id: String { rawValue }

    public var symbol: String { rawValue }

    public var displayName: String {
        switch self {
        case .kg: "Kilograms (kg)"
        case .lb: "Pounds (lb)"
        }
    }

    public func fromKilograms(_ kilograms: Double) -> Double {
        switch self {
        case .kg: kilograms
        case .lb: kilograms * Self.poundsPerKilogram
        }
    }

    public func toKilograms(_ value: Double) -> Double {
        switch self {
        case .kg: value
        case .lb: value / Self.poundsPerKilogram
        }
    }

    /// Common plate / stepper increments, expressed in this unit.
    public var incrementOptions: [Double] {
        switch self {
        case .kg: [0.5, 1, 1.25, 2, 2.5, 5, 10]
        case .lb: [1, 2.5, 5, 10, 20]
        }
    }

    /// The option closest to a value stored in kilograms. Used to drive pickers
    /// without floating-point equality problems after unit conversion.
    public func closestIncrementOption(toKilograms kilograms: Double) -> Double {
        let value = fromKilograms(kilograms)
        return incrementOptions.min { abs($0 - value) < abs($1 - value) } ?? value
    }
}

/// Formats stored kilogram values for display in the user's unit.
public enum WeightFormatter {
    /// "62.5 kg", "137.8 lb". Shows at most two decimals, trimming trailing zeros.
    public static func string(
        fromKilograms kilograms: Double,
        unit: WeightUnit,
        includeUnit: Bool = true,
        locale: Locale = .current
    ) -> String {
        let number = value(fromKilograms: kilograms, unit: unit)
            .formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
        return includeUnit ? "\(number) \(unit.symbol)" : number
    }

    /// The converted value rounded to two decimals (avoids 4.99999 after kg → lb → kg).
    public static func value(fromKilograms kilograms: Double, unit: WeightUnit) -> Double {
        (unit.fromKilograms(kilograms) * 100).rounded() / 100
    }
}
