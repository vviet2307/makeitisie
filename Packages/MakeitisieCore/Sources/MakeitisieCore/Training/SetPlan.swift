import Foundation

/// Which set comes next and with what load, as shown on the rest timer, the
/// Lock Screen and the rest notification: "Set 2 of 3 · 80 kg × 8".
public struct SetPlan: Codable, Equatable, Sendable {
    /// 1-based position among the exercise's sets.
    public var number: Int
    /// Sets planned for the exercise.
    public var count: Int
    public var weightKg: Double
    public var reps: Int

    public init(number: Int, count: Int, weightKg: Double, reps: Int) {
        self.number = number
        self.count = count
        self.weightKg = weightKg
        self.reps = reps
    }

    /// "Set 2 of 3"
    public var position: String {
        "Set \(number) of \(count)"
    }

    /// "Set 2 of 3 · 80 kg × 8", or "Set 2 of 3 · 12 reps" when unloaded.
    public func description(unit: WeightUnit, locale: Locale = .current) -> String {
        let load = PerformedSetFormatter.string(for: PerformedSet(weightKg: weightKg, reps: reps), unit: unit, locale: locale)
        return "\(position) · \(load)"
    }
}
