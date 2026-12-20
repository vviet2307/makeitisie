import Foundation

/// How hard a session felt.
public enum CardioIntensity: String, CaseIterable, Sendable {
    case light
    case moderate
    case vigorous

    /// RPE 1–4 light, 5–6 moderate, 7–10 vigorous.
    public init(rpe: Int) {
        switch rpe {
        case ...4: self = .light
        case 5...6: self = .moderate
        default: self = .vigorous
        }
    }

    /// Zones 1–2 light, zone 3 moderate, zones 4–5 vigorous.
    public init(zone: HeartRateZone) {
        switch zone {
        case .one, .two: self = .light
        case .three: self = .moderate
        case .four, .five: self = .vigorous
        }
    }
}

/// Heart-rate training zones as shares of maximum heart rate.
public enum HeartRateZone: Int, CaseIterable, Comparable, Sendable {
    case one = 1
    case two
    case three
    case four
    case five

    public static func < (lhs: HeartRateZone, rhs: HeartRateZone) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var title: String { "Zone \(rawValue)" }

    public var feel: String {
        switch self {
        case .one: "Very easy"
        case .two: "Easy, can hold a conversation"
        case .three: "Steady, talking gets harder"
        case .four: "Hard"
        case .five: "All out"
        }
    }

    /// 50–60 %, 60–70 %, 70–80 %, 80–90 %, 90–100 % of maximum.
    public var shareOfMax: ClosedRange<Double> {
        switch self {
        case .one: 0.5...0.6
        case .two: 0.6...0.7
        case .three: 0.7...0.8
        case .four: 0.8...0.9
        case .five: 0.9...1.0
        }
    }
}

public enum HeartRate {
    public static let validRange = 30...230

    /// Tanaka: 208 − 0.7 × age.
    public static func estimatedMax(age: Int) -> Int {
        Int((208 - 0.7 * Double(age)).rounded())
    }

    /// The zone `bpm` falls in; `nil` under 50 % of maximum.
    public static func zone(for bpm: Int, maxHeartRate: Int) -> HeartRateZone? {
        guard maxHeartRate > 0, bpm > 0 else { return nil }
        let share = Double(bpm) / Double(maxHeartRate)
        guard share >= HeartRateZone.one.shareOfMax.lowerBound else { return nil }
        return HeartRateZone.allCases.last { share >= $0.shareOfMax.lowerBound }
    }

    /// Whole beats per minute for a zone: "Zone 2: 113–132 bpm".
    public static func range(of zone: HeartRateZone, maxHeartRate: Int) -> ClosedRange<Int> {
        let lower = Int((Double(maxHeartRate) * zone.shareOfMax.lowerBound).rounded())
        let upper = Int((Double(maxHeartRate) * zone.shareOfMax.upperBound).rounded())
        return lower...Swift.max(lower, upper)
    }
}

/// What the estimate needs from a session.
public struct CardioEnergyInput: Equatable, Sendable {
    public var type: CardioType
    public var durationSeconds: Int
    public var bodyWeightKg: Double
    public var speedKmh: Double?
    public var inclinePercent: Double?
    public var rpe: Int?
    public var avgHeartRate: Int?
    /// From age; needed to read intensity from heart rate.
    public var maxHeartRate: Int?

    public init(
        type: CardioType,
        durationSeconds: Int,
        bodyWeightKg: Double,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil,
        rpe: Int? = nil,
        avgHeartRate: Int? = nil,
        maxHeartRate: Int? = nil
    ) {
        self.type = type
        self.durationSeconds = durationSeconds
        self.bodyWeightKg = bodyWeightKg
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
        self.rpe = rpe
        self.avgHeartRate = avgHeartRate
        self.maxHeartRate = maxHeartRate
    }
}

/// An estimate with how it was made.
public struct CardioEnergyEstimate: Equatable, Sendable {
    public enum Method: Equatable, Sendable {
        /// ACSM treadmill equations from speed and incline.
        case speedAndIncline
        /// A typical MET value for the type at this intensity.
        case typicalEffort(CardioIntensity)
    }

    public var met: Double
    public var kcal: Int
    public var method: Method

    /// "≈ 320 kcal"
    public var label: String { "≈ \(kcal.formatted()) kcal" }
}

/// Calories burned: MET × body weight (kg) × hours. Walking and running with
/// a known speed use the ACSM treadmill equations; everything else uses
/// typical MET values (Compendium of Physical Activities) for the type and
/// how hard it felt. Estimates are often off by 20–40 %, so they are always
/// shown as approximate.
public enum CardioEnergy {
    enum Gait {
        case walking
        case running
    }

    /// Unknown effort counts as moderate.
    public static let defaultIntensity = CardioIntensity.moderate

    public static func estimate(_ input: CardioEnergyInput) -> CardioEnergyEstimate {
        let hours = Double(Swift.max(0, input.durationSeconds)) / 3600
        let weight = input.bodyWeightKg.isFinite ? Swift.max(0, input.bodyWeightKg) : 0
        let (met, method) = metAndMethod(for: input)
        let kcal = Int((met * weight * hours).rounded())
        return CardioEnergyEstimate(met: met, kcal: kcal, method: method)
    }

    /// RPE first, then the heart-rate zone, then moderate.
    public static func intensity(rpe: Int?, avgHeartRate: Int?, maxHeartRate: Int?) -> CardioIntensity {
        if let rpe {
            return CardioIntensity(rpe: rpe)
        }
        if let avgHeartRate, let maxHeartRate, let zone = HeartRate.zone(for: avgHeartRate, maxHeartRate: maxHeartRate) {
            return CardioIntensity(zone: zone)
        }
        if avgHeartRate != nil, maxHeartRate != nil {
            // Under 50 % of maximum.
            return .light
        }
        return defaultIntensity
    }

    /// Typical MET values by type and intensity.
    public static func typicalMET(for type: CardioType, intensity: CardioIntensity) -> Double {
        let values: (light: Double, moderate: Double, vigorous: Double) = switch type {
        case .inclineWalk: (3.5, 5.5, 8.0)
        case .outdoorWalk: (2.8, 3.5, 5.0)
        case .bike: (3.5, 6.8, 8.8)
        case .stairClimber: (5.0, 7.5, 9.0)
        case .rower: (4.8, 7.0, 8.5)
        case .elliptical: (4.0, 5.0, 7.0)
        case .run: (7.0, 9.0, 11.0)
        case .intervals: (5.0, 7.0, 8.5)
        case .other: (3.0, 5.0, 7.0)
        }
        switch intensity {
        case .light: return values.light
        case .moderate: return values.moderate
        case .vigorous: return values.vigorous
        }
    }

    /// ACSM: walking VO2 = 0.1·S + 1.8·S·G + 3.5, running VO2 = 0.2·S +
    /// 0.9·S·G + 3.5 (S in m/min, G as a fraction, VO2 in ml/kg/min);
    /// MET = VO2 / 3.5.
    static func treadmillMET(speedKmh: Double, inclinePercent: Double, gait: Gait) -> Double {
        let metersPerMinute = speedKmh * 1000 / 60
        let grade = Swift.min(Swift.max(inclinePercent, 0), 40) / 100
        let vo2: Double = switch gait {
        case .walking: 0.1 * metersPerMinute + 1.8 * metersPerMinute * grade + 3.5
        case .running: 0.2 * metersPerMinute + 0.9 * metersPerMinute * grade + 3.5
        }
        return vo2 / 3.5
    }

    private static func metAndMethod(for input: CardioEnergyInput) -> (Double, CardioEnergyEstimate.Method) {
        if let gait = input.type.gait, let speed = input.speedKmh, speed.isFinite, speed > 0 {
            let incline = input.inclinePercent.flatMap { $0.isFinite ? $0 : nil } ?? 0
            return (treadmillMET(speedKmh: speed, inclinePercent: incline, gait: gait), .speedAndIncline)
        }
        let intensity = intensity(rpe: input.rpe, avgHeartRate: input.avgHeartRate, maxHeartRate: input.maxHeartRate)
        return (typicalMET(for: input.type, intensity: intensity), .typicalEffort(intensity))
    }
}
