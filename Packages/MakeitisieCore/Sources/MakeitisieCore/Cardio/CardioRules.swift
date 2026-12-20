import Foundation

/// Why a cardio session's details can't be saved.
public enum CardioError: LocalizedError, Equatable, Sendable {
    case durationOutOfRange
    case distanceOutOfRange
    case heartRateOutOfRange
    case rpeOutOfRange
    case speedOutOfRange
    case inclineOutOfRange
    case levelOutOfRange
    case invalidIntervalPlan

    public var message: String {
        switch self {
        case .durationOutOfRange: "Duration must be between 1 minute and 6 hours."
        case .distanceOutOfRange: "Distance must be between 0 and 200 km."
        case .heartRateOutOfRange: "Average heart rate must be between 30 and 230 bpm."
        case .rpeOutOfRange: "Effort must be between 1 and 10."
        case .speedOutOfRange: "Speed must be between 0.5 and 30 km/h."
        case .inclineOutOfRange: "Incline must be between 0 and 40 %."
        case .levelOutOfRange: "Level must be between 1 and 40."
        case .invalidIntervalPlan: "Work 5 s–10 min, rest 0–10 min, 1–30 rounds."
        }
    }

    public var errorDescription: String? { message }
}

/// Details entered when a session ends (or is logged afterwards). Every
/// field but the duration is optional.
public struct CardioDetails: Equatable, Sendable {
    public var durationSeconds: Int
    public var distanceKm: Double?
    public var avgHeartRate: Int?
    public var rpe: Int?
    public var speedKmh: Double?
    public var inclinePercent: Double?
    public var level: Int?

    public init(
        durationSeconds: Int,
        distanceKm: Double? = nil,
        avgHeartRate: Int? = nil,
        rpe: Int? = nil,
        speedKmh: Double? = nil,
        inclinePercent: Double? = nil,
        level: Int? = nil
    ) {
        self.durationSeconds = durationSeconds
        self.distanceKm = distanceKm
        self.avgHeartRate = avgHeartRate
        self.rpe = rpe
        self.speedKmh = speedKmh
        self.inclinePercent = inclinePercent
        self.level = level
    }

    public func validated() throws(CardioError) -> CardioDetails {
        guard CardioRules.durationRange.contains(durationSeconds) else { throw .durationOutOfRange }
        try Self.check(distanceKm, in: CardioRules.distanceRangeKm, else: .distanceOutOfRange)
        try Self.check(avgHeartRate, in: HeartRate.validRange, else: .heartRateOutOfRange)
        try Self.check(rpe, in: CardioRules.rpeRange, else: .rpeOutOfRange)
        try Self.check(speedKmh, in: CardioRules.speedRangeKmh, else: .speedOutOfRange)
        try Self.check(inclinePercent, in: CardioRules.inclineRange, else: .inclineOutOfRange)
        try Self.check(level, in: CardioRules.levelRange, else: .levelOutOfRange)
        return self
    }

    /// Why the details can't be saved, or `nil` when they can.
    public var validationError: CardioError? {
        do throws(CardioError) {
            _ = try validated()
            return nil
        } catch {
            return error
        }
    }

    private static func check<Value: Comparable>(
        _ value: Value?,
        in range: ClosedRange<Value>,
        else error: CardioError
    ) throws(CardioError) {
        guard let value else { return }
        guard range.contains(value) else { throw error }
    }

    private static func check(
        _ value: Double?,
        in range: ClosedRange<Double>,
        else error: CardioError
    ) throws(CardioError) {
        guard let value else { return }
        guard value.isFinite, range.contains(value) else { throw error }
    }
}

/// Limits and stepper increments for cardio details.
public enum CardioRules {
    public static let durationRange = 60...(6 * 3_600)
    public static let distanceRangeKm: ClosedRange<Double> = 0...200
    public static let rpeRange = 1...10
    public static let speedRangeKmh: ClosedRange<Double> = 0.5...30
    public static let inclineRange: ClosedRange<Double> = 0...40
    public static let levelRange = 1...40

    /// Steps in the display unit: 0.1 km or mi, 0.1 km/h or mph, 0.5 %.
    public static let distanceStep = 0.1
    public static let speedStep = 0.1
    public static let inclineStep = 0.5
    public static let durationStepMinutes = 1
    public static let heartRateStep = 1

    /// Starting values for steppers when nothing is known yet.
    public static let defaultSpeedKmh = 5.0
    public static let defaultRunSpeedKmh = 9.0
    public static let defaultInclinePercent = 10.0
    public static let defaultLevel = 8
    public static let defaultHeartRate = 130

    /// Steps `value` by `delta` on a grid of `step`, then clamps to `range`.
    public static func step(_ value: Double, by delta: Double, step: Double, in range: ClosedRange<Double>) -> Double {
        guard step > 0 else { return value }
        let start = value.isFinite ? value : range.lowerBound
        let stepped = ((start + delta) / step).rounded() * step
        let rounded = (stepped * 1_000).rounded() / 1_000
        return Swift.min(Swift.max(rounded, range.lowerBound), range.upperBound)
    }
}
