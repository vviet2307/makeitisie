import Foundation
import MakeitisieCore

/// Cardio numbers for display. Distances and speeds follow the distance
/// unit (km with kg, miles with lb); everything is stored metric.
enum CardioFormat {
    static let accuracyNote = "Calorie-burn estimates are often off by 20–40 %."

    /// "45 min", "1 h 05 min"
    static func duration(_ seconds: Int) -> String {
        let minutes = Int((Double(max(0, seconds)) / 60).rounded())
        guard minutes >= 60 else { return "\(minutes) min" }
        let remainder = minutes % 60
        return "\(minutes / 60) h \(remainder < 10 ? "0" : "")\(remainder) min"
    }

    /// "3.2", in the display unit.
    static func distanceNumber(km: Double, unit: DistanceUnit) -> String {
        oneDecimal(unit.fromKilometers(km))
    }

    /// "3.2 km", "2.0 mi"
    static func distance(km: Double, unit: DistanceUnit) -> String {
        "\(distanceNumber(km: km, unit: unit)) \(unit.symbol)"
    }

    /// "5.0 km/h", "3.1 mph"
    static func speed(kmh: Double, unit: DistanceUnit) -> String {
        "\(oneDecimal(unit.fromKilometers(kmh))) \(unit.speedSymbol)"
    }

    /// "10 %", "10.5 %"
    static func incline(_ percent: Double) -> String {
        "\(percent.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))) %"
    }

    /// "Level 8"
    static func level(_ level: Int) -> String {
        "Level \(level)"
    }

    /// "130 bpm"
    static func heartRate(_ bpm: Int) -> String {
        "\(bpm) bpm"
    }

    /// "5.0 km/h · 10 %", "Level 8"; `nil` when nothing is set.
    static func machine(_ settings: CardioMachineSettings, unit: DistanceUnit) -> String? {
        let parts = [
            settings.speedKmh.map { speed(kmh: $0, unit: unit) },
            settings.inclinePercent.map { incline($0) },
            settings.level.map { level($0) },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "Zone 2 · Easy, can hold a conversation"; `nil` without a maximum
    /// heart rate (no birth year in the profile).
    static func zoneCaption(bpm: Int, maxHeartRate: Int?) -> String? {
        guard let maxHeartRate else { return nil }
        guard let zone = HeartRate.zone(for: bpm, maxHeartRate: maxHeartRate) else {
            return "Below zone 1 · Very light"
        }
        return "\(zone.title) · \(zone.feel)"
    }

    /// "Moderate"
    static func rpeCaption(_ rpe: Int) -> String {
        CardioIntensity(rpe: rpe).title
    }

    /// How the estimate was made.
    static func method(_ method: CardioEnergyEstimate.Method) -> String {
        switch method {
        case .speedAndIncline:
            "From speed and incline (ACSM treadmill equations)."
        case let .typicalEffort(intensity):
            "Typical for a \(intensity.title.lowercased()) effort. Add heart rate or RPE to refine it."
        }
    }

    /// Which body weight the estimate uses.
    static func weightNote(_ context: CardioEnergyContext, unit: WeightUnit) -> String {
        let weight = BodyWeightFormat.weight(context.bodyWeightKg, unit: unit)
        return context.usesDefaultWeight
            ? "Assumes \(weight). Log your weight in Progress for a closer estimate."
            : "Based on your latest weigh-in, \(weight)."
    }

    /// "1 session", "3 sessions"
    static func sessions(_ count: Int) -> String {
        count == 1 ? "1 session" : "\(count) sessions"
    }

    private static func oneDecimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).grouping(.never))
    }
}

extension CardioIntensity {
    var title: String {
        switch self {
        case .light: "Light"
        case .moderate: "Moderate"
        case .vigorous: "Vigorous"
        }
    }
}

/// Stepper arithmetic for cardio values. Speed and distance step by 0.1 in
/// the display unit and are returned in metric, clamped to the stored range.
enum CardioStepping {
    /// RPE a new rating starts from.
    static let defaultRPE = 6
    /// Coarse duration jump, for fixing a forgotten stop quickly.
    static let coarseDurationMinutes = 10

    static func speed(_ kmh: Double, by steps: Int, unit: DistanceUnit) -> Double {
        stepped(kmh, by: steps, step: CardioRules.speedStep, unit: unit, range: CardioRules.speedRangeKmh)
    }

    static func distance(_ km: Double, by steps: Int, unit: DistanceUnit) -> Double {
        stepped(km, by: steps, step: CardioRules.distanceStep, unit: unit, range: CardioRules.distanceRangeKm)
    }

    static func incline(_ percent: Double, by steps: Int) -> Double {
        CardioRules.step(
            percent,
            by: Double(steps) * CardioRules.inclineStep,
            step: CardioRules.inclineStep,
            in: CardioRules.inclineRange
        )
    }

    static func level(_ level: Int, by steps: Int) -> Int {
        clamp(level + steps, to: CardioRules.levelRange)
    }

    static func heartRate(_ bpm: Int, by steps: Int) -> Int {
        clamp(bpm + steps * CardioRules.heartRateStep, to: HeartRate.validRange)
    }

    static func rpe(_ rpe: Int, by steps: Int) -> Int {
        clamp(rpe + steps, to: CardioRules.rpeRange)
    }

    /// Snaps to whole minutes, then steps by `minutes`, within 1 min–6 h.
    static func duration(_ seconds: Int, byMinutes minutes: Int) -> Int {
        let wholeMinutes = Int((Double(seconds) / 60).rounded())
        return clamp((wholeMinutes + minutes) * 60, to: CardioRules.durationRange)
    }

    /// Interval work or rest length on the 5 s grid.
    static func intervalSeconds(_ seconds: Int, by steps: Int, in range: ClosedRange<Int>) -> Int {
        let step = IntervalPlan.secondsStep
        let snapped = Int((Double(seconds) / Double(step)).rounded()) * step
        return clamp(snapped + steps * step, to: range)
    }

    static func rounds(_ rounds: Int, by steps: Int) -> Int {
        clamp(rounds + steps, to: IntervalPlan.roundsRange)
    }

    /// A first distance: speed × time when the speed is known, else 1 unit.
    static func startingDistance(speedKmh: Double?, durationSeconds: Int, unit: DistanceUnit) -> Double {
        let estimate = speedKmh.map { $0 * Double(durationSeconds) / 3_600 } ?? unit.toKilometers(1)
        return distance(estimate, by: 0, unit: unit)
    }

    private static func stepped(
        _ metric: Double,
        by steps: Int,
        step: Double,
        unit: DistanceUnit,
        range: ClosedRange<Double>
    ) -> Double {
        let displayRange = unit.fromKilometers(range.lowerBound)...unit.fromKilometers(range.upperBound)
        let display = CardioRules.step(unit.fromKilometers(metric), by: Double(steps) * step, step: step, in: displayRange)
        // Converting back can land a hair outside the stored range.
        return clamp(unit.toKilometers(display), to: range)
    }

    private static func clamp<Value: Comparable>(_ value: Value, to range: ClosedRange<Value>) -> Value {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
