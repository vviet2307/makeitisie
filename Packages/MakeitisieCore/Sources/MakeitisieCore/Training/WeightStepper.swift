import Foundation

/// Weight stepper arithmetic for set rows.
///
/// Weights are stored in kilograms, but stepping happens on the grid of the
/// user's display unit, so "+" on 135 lb gives 140 lb (not 137.5 lb converted
/// back and forth). A value that is off the grid (e.g. 61 kg with a 2.5 kg
/// step) snaps to the next grid point in the stepping direction.
public struct WeightStepper: Equatable, Sendable {
    /// Upper bound for any logged weight. High enough for loaded leg-press sleds.
    public static let maximumKilograms: Double = 1_000

    /// Absorbs floating-point noise from unit conversion (24.999999 steps → 25).
    private static let tolerance = 1e-6

    public let unit: WeightUnit
    /// Step in the display unit; always positive.
    public let step: Double

    /// - Parameter step: Step in the display unit. Invalid values (≤ 0, NaN)
    ///   fall back to the unit's smallest increment option.
    public init(unit: WeightUnit, step: Double) {
        self.unit = unit
        let fallback = unit.incrementOptions.first ?? 1
        self.step = step.isFinite && step > 0 ? step : fallback
    }

    /// Uses a step stored in kilograms (as in settings), snapped to the unit's
    /// increment options.
    public init(unit: WeightUnit, stepKilograms: Double) {
        self.init(unit: unit, step: unit.closestIncrementOption(toKilograms: stepKilograms))
    }

    /// The next grid value above `kilograms`, in kilograms.
    public func increment(kilograms: Double) -> Double {
        let value = displayValue(of: kilograms)
        let steps = (value / step + Self.tolerance).rounded(.down) + 1
        return storedValue(fromDisplay: Swift.min(steps * step, maximumDisplayValue))
    }

    /// The next grid value below `kilograms`, in kilograms. Never negative.
    public func decrement(kilograms: Double) -> Double {
        let value = displayValue(of: kilograms)
        let steps = (value / step - Self.tolerance).rounded(.up) - 1
        return storedValue(fromDisplay: Swift.max(steps * step, 0))
    }

    public func canIncrement(kilograms: Double) -> Bool {
        displayValue(of: kilograms) < maximumDisplayValue
    }

    public func canDecrement(kilograms: Double) -> Bool {
        displayValue(of: kilograms) > 0
    }

    private var maximumDisplayValue: Double {
        WeightFormatter.value(fromKilograms: Self.maximumKilograms, unit: unit)
    }

    private func displayValue(of kilograms: Double) -> Double {
        guard kilograms.isFinite else { return 0 }
        return Swift.max(0, WeightFormatter.value(fromKilograms: kilograms, unit: unit))
    }

    private func storedValue(fromDisplay value: Double) -> Double {
        unit.toKilograms((value * 100).rounded() / 100)
    }
}
