import Foundation

/// A finished cardio session as the stats read it.
public struct CardioRecord: Equatable, Sendable {
    public var type: CardioType
    public var startedAt: Date
    public var durationSeconds: Int
    public var distanceKm: Double?
    public var avgHeartRate: Int?
    public var estimatedKcal: Double?

    public init(
        type: CardioType,
        startedAt: Date,
        durationSeconds: Int,
        distanceKm: Double? = nil,
        avgHeartRate: Int? = nil,
        estimatedKcal: Double? = nil
    ) {
        self.type = type
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.distanceKm = distanceKm
        self.avgHeartRate = avgHeartRate
        self.estimatedKcal = estimatedKcal
    }
}

/// One calendar week of cardio.
public struct CardioWeek: Equatable, Sendable, Identifiable {
    /// Start of the week (the locale's first weekday).
    public var start: Date
    public var minutes: Int
    public var distanceKm: Double
    public var sessions: Int

    public var id: Date { start }
}

/// Weekly totals and per-day calories for the cardio screens and Nutrition.
public enum CardioStats {
    public static let chartWeeks = 12

    /// The `count` weeks ending with the one containing `now`, oldest first,
    /// empty weeks included.
    public static func weeks(
        _ records: [CardioRecord],
        endingAt now: Date,
        count: Int = chartWeeks,
        calendar: Calendar = .current
    ) -> [CardioWeek] {
        guard count > 0, let current = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return (0..<count).reversed().compactMap { offset -> CardioWeek? in
            guard let start = calendar.date(byAdding: .weekOfYear, value: -offset, to: current.start),
                  let interval = calendar.dateInterval(of: .weekOfYear, for: start) else { return nil }
            let inWeek = records.filter { $0.startedAt >= interval.start && $0.startedAt < interval.end }
            let seconds = inWeek.reduce(0) { $0 + Swift.max(0, $1.durationSeconds) }
            return CardioWeek(
                start: interval.start,
                minutes: Int((Double(seconds) / 60).rounded()),
                distanceKm: inWeek.reduce(0) { $0 + ($1.distanceKm ?? 0) },
                sessions: inWeek.count
            )
        }
    }

    /// Average minutes a week, rounded; 0 for no weeks.
    public static func averageMinutes(_ weeks: [CardioWeek]) -> Int {
        guard !weeks.isEmpty else { return 0 }
        return Int((Double(weeks.reduce(0) { $0 + $1.minutes }) / Double(weeks.count)).rounded())
    }

    /// Estimated calories from sessions that started on `day`.
    public static func kcal(on day: Date, from records: [CardioRecord], calendar: Calendar = .current) -> Int {
        let total = records
            .filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
            .reduce(0) { $0 + ($1.estimatedKcal ?? 0) }
        return Int(total.rounded())
    }
}

/// Too much high-intensity work in a deficit eats into recovery and lifting:
/// from the 3rd interval session in 7 days, suggest swapping one for Zone 2.
public enum HIITGuard {
    public static let windowDays = 7
    public static let limit = 3

    public static let suggestion = "That's 3 interval sessions in 7 days while you're in a calorie deficit. Swap one for Zone 2, an easy pace you can talk at: it helps recovery and keeps your lifting strong."

    /// Interval sessions that started in the 7 days ending at `now`.
    public static func count(in records: [CardioRecord], endingAt now: Date) -> Int {
        let windowStart = now.addingTimeInterval(-TimeInterval(windowDays) * 86_400)
        return records.filter { $0.type == .intervals && $0.startedAt > windowStart && $0.startedAt <= now }.count
    }

    /// - Parameter sessions: Interval sessions in the window, counting one
    ///   about to start.
    public static func suggestsZone2(sessions: Int, isInDeficit: Bool) -> Bool {
        isInDeficit && sessions >= limit
    }
}
