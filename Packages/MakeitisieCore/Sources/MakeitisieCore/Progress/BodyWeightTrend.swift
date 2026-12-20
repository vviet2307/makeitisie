import Foundation

/// One weigh-in, from any source (manual today, HealthKit later).
public struct BodyWeightSample: Equatable, Sendable {
    public var date: Date
    public var kg: Double

    public init(date: Date, kg: Double) {
        self.date = date
        self.kg = kg
    }
}

/// Limits and stepping for logging body weight with steppers, no keyboard.
public enum BodyWeightRules {
    public static let validKilograms: ClosedRange<Double> = 20...400
    /// Where the log sheet starts without any history.
    public static let defaultKilograms = 80.0

    public static func isValid(_ kilograms: Double) -> Bool {
        kilograms.isFinite && validKilograms.contains(kilograms)
    }

    /// 0.1 kg or 0.2 lb.
    public static func fineStep(for unit: WeightUnit) -> Double {
        unit == .kg ? 0.1 : 0.2
    }

    /// 1 kg or 2 lb.
    public static func coarseStep(for unit: WeightUnit) -> Double {
        unit == .kg ? 1 : 2
    }

    /// Steps by `delta` in the display unit, rounded to one decimal there and
    /// kept inside the valid range. Returns kilograms.
    public static func step(_ kilograms: Double, by delta: Double, unit: WeightUnit) -> Double {
        let start = kilograms.isFinite ? kilograms : defaultKilograms
        let display = WeightFormatter.value(fromKilograms: start, unit: unit)
        let stepped = ((display + delta) * 10).rounded() / 10
        return Swift.min(Swift.max(unit.toKilograms(stepped), validKilograms.lowerBound), validKilograms.upperBound)
    }
}

/// Body weight with daily noise smoothed out: one value per day, a trailing
/// 7-day average, the change since the first weigh-in and the weekly rate.
public struct BodyWeightTrend: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        /// Start of the day.
        public var date: Date
        /// That day's weigh-in (the latest one when there were several).
        public var kg: Double
        /// Mean of the weigh-ins in the 7 days ending on this day.
        public var averageKg: Double

        public var id: Date { date }
    }

    public static let averageWindowDays = 7
    /// The weekly rate is fitted over this many days ending at the latest.
    public static let rateWindowDays = 28
    /// Shorter spans give no rate: a few days of water weight say nothing.
    public static let minimumRateSpanDays = 7

    /// Oldest first, one per day with a weigh-in.
    public var days: [Day]
    /// Latest 7-day average minus the first; `nil` with fewer than two days.
    public var changeKg: Double?
    /// Least-squares slope over the last 28 days, per week; negative is a
    /// loss. `nil` when those days span less than a week.
    public var weeklyRateKg: Double?

    public var latest: Day? { days.last }

    public static func make(samples: [BodyWeightSample], calendar: Calendar = .current) -> BodyWeightTrend {
        let days = averaged(dailyValues(from: samples, calendar: calendar), calendar: calendar)
        let change: Double? = days.count >= 2 ? (days[days.count - 1].averageKg - days[0].averageKg) : nil
        return BodyWeightTrend(days: days, changeKg: change, weeklyRateKg: weeklyRate(of: days, calendar: calendar))
    }

    /// Days on or after `start`, for a chart's time range.
    public func days(since start: Date) -> [Day] {
        days.filter { $0.date >= start }
    }

    // MARK: - Helpers

    /// The latest valid weigh-in of each day, oldest day first.
    private static func dailyValues(from samples: [BodyWeightSample], calendar: Calendar) -> [(date: Date, kg: Double)] {
        var latestByDay: [Date: BodyWeightSample] = [:]
        for sample in samples where BodyWeightRules.isValid(sample.kg) {
            let day = calendar.startOfDay(for: sample.date)
            if let existing = latestByDay[day], existing.date > sample.date { continue }
            latestByDay[day] = sample
        }
        return latestByDay
            .map { (date: $0.key, kg: $0.value.kg) }
            .sorted { $0.date < $1.date }
    }

    private static func averaged(_ values: [(date: Date, kg: Double)], calendar: Calendar) -> [Day] {
        var days: [Day] = []
        var windowStart = 0
        var windowSum = 0.0
        for (index, value) in values.enumerated() {
            windowSum += value.kg
            while windowStart < index,
                  dayDistance(from: values[windowStart].date, to: value.date, calendar: calendar) >= averageWindowDays {
                windowSum -= values[windowStart].kg
                windowStart += 1
            }
            let count = Double(index - windowStart + 1)
            days.append(Day(date: value.date, kg: value.kg, averageKg: windowSum / count))
        }
        return days
    }

    private static func weeklyRate(of days: [Day], calendar: Calendar) -> Double? {
        guard let latest = days.last else { return nil }
        let points = days.compactMap { day -> (x: Double, y: Double)? in
            let distance = dayDistance(from: day.date, to: latest.date, calendar: calendar)
            guard distance < rateWindowDays else { return nil }
            return (x: Double(-distance), y: day.kg)
        }
        guard points.count >= 2,
              let first = points.first,
              -first.x >= Double(minimumRateSpanDays) else { return nil }

        let meanX = points.reduce(0) { $0 + $1.x } / Double(points.count)
        let meanY = points.reduce(0) { $0 + $1.y } / Double(points.count)
        let covariance = points.reduce(0) { $0 + ($1.x - meanX) * ($1.y - meanY) }
        let variance = points.reduce(0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        guard variance > 0 else { return nil }
        return covariance / variance * 7
    }

    /// Whole calendar days between two day starts (safe across DST changes).
    private static func dayDistance(from start: Date, to end: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }
}
