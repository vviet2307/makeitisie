import Foundation
import MakeitisieCore
import Observation

/// The "Log weight" sheet: steppers instead of a keyboard, pre-filled with
/// the last weigh-in, and a date (today or earlier).
@MainActor
@Observable
final class LogWeightViewModel {
    private(set) var kilograms: Double
    var date: Date
    let unit: WeightUnit
    /// The latest date the picker allows.
    let latestDate: Date
    var errorAlert = ErrorAlert()

    private let source: any BodyWeightSource

    init(source: any BodyWeightSource, unit: WeightUnit, lastKilograms: Double?, now: Date = .now) {
        self.source = source
        self.unit = unit
        self.kilograms = lastKilograms.flatMap { BodyWeightRules.isValid($0) ? $0 : nil } ?? BodyWeightRules.defaultKilograms
        self.date = now
        self.latestDate = now
    }

    /// "82.4", in the display unit.
    var valueText: String {
        BodyWeightFormat.number(kilograms, unit: unit)
    }

    var fineStep: Double { BodyWeightRules.fineStep(for: unit) }
    var coarseStep: Double { BodyWeightRules.coarseStep(for: unit) }

    var canDecrement: Bool {
        BodyWeightRules.step(kilograms, by: -fineStep, unit: unit) < kilograms
    }

    var canIncrement: Bool {
        BodyWeightRules.step(kilograms, by: fineStep, unit: unit) > kilograms
    }

    func step(by delta: Double) {
        kilograms = BodyWeightRules.step(kilograms, by: delta, unit: unit)
    }

    /// Saves the weigh-in (replacing that day's). Returns `false` and shows
    /// the error when it fails.
    func save() -> Bool {
        do {
            try source.log(kilograms: kilograms, on: date)
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }
}

/// Body-weight numbers for display: one decimal in the user's unit.
enum BodyWeightFormat {
    /// "82.4"
    static func number(_ kilograms: Double, unit: WeightUnit) -> String {
        unit.fromKilograms(kilograms).formatted(.number.precision(.fractionLength(1)).grouping(.never))
    }

    /// "82.4 kg"
    static func weight(_ kilograms: Double, unit: WeightUnit) -> String {
        "\(number(kilograms, unit: unit)) \(unit.symbol)"
    }

    /// "+0.4 kg", "−1.2 kg", "0.0 kg"; `suffix` such as "/wk".
    static func change(_ kilograms: Double, unit: WeightUnit, suffix: String = "") -> String {
        let value = (unit.fromKilograms(kilograms) * 10).rounded() / 10
        let magnitude = abs(value).formatted(.number.precision(.fractionLength(1)).grouping(.never))
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "")
        return "\(sign)\(magnitude) \(unit.symbol)\(suffix)"
    }
}
