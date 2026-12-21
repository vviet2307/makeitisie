import Foundation
import MakeitisieCore
import Observation

/// One session's average heart rate, for the heart-rate chart.
struct CardioHeartRatePoint: Identifiable, Equatable {
    /// The session's start.
    let id: Date
    let bpm: Int
    let type: CardioType

    var date: Date { id }
}

/// The last 12 weeks of cardio: weekly minutes against the goal, weekly
/// distance, and average heart rate per session.
@MainActor
@Observable
final class CardioProgressViewModel {
    /// Oldest first, empty weeks included.
    private(set) var weeks: [CardioWeek] = []
    /// Oldest first; sessions with a heart rate only.
    private(set) var heartRates: [CardioHeartRatePoint] = []
    private(set) var targetMinutes = 150
    private(set) var distanceUnit: DistanceUnit = .km
    var errorAlert = ErrorAlert()

    private let cardio: CardioService
    private let settings: SettingsRepository
    private let calendar: Calendar

    init(services: AppServices, calendar: Calendar = .current) {
        self.cardio = services.cardio
        self.settings = services.settings
        self.calendar = calendar
    }

    func load(now: Date = .now) {
        do {
            let current = try settings.current()
            targetMinutes = current.weeklyCardioTargetMinutes
            distanceUnit = DistanceUnit(weightUnit: current.weightUnit)
            let records = try cardio.records()
            weeks = CardioStats.weeks(records, endingAt: now, count: CardioStats.chartWeeks, calendar: calendar)
            let windowStart = weeks.first?.start ?? now
            heartRates = records
                .filter { $0.startedAt >= windowStart }
                .compactMap { record in
                    record.avgHeartRate.map { CardioHeartRatePoint(id: record.startedAt, bpm: $0, type: record.type) }
                }
        } catch {
            errorAlert.show(error)
        }
    }

    var hasSessions: Bool { weeks.contains { $0.sessions > 0 } }

    var hasDistance: Bool { weeks.contains { $0.distanceKm > 0 } }

    /// Minutes a week over the 12 weeks, rounded.
    var averageMinutes: Int {
        CardioStats.averageMinutes(weeks)
    }

    var totalSessions: Int { weeks.reduce(0) { $0 + $1.sessions } }

    /// Weeks at or above the goal.
    var weeksOnGoal: Int { weeks.filter { $0.minutes >= targetMinutes }.count }

    /// VoiceOver's summary of the weekly minutes chart.
    var minutesChartSummary: String {
        let sessions = totalSessions == 1 ? "1 session" : "\(totalSessions) sessions"
        return "\(sessions) in \(weeks.count) weeks, \(averageMinutes) min a week on average. "
            + "Goal \(targetMinutes) min, reached in \(weeksOnGoal) of \(weeks.count) weeks."
    }

    /// VoiceOver's summary of the weekly distance chart.
    var distanceChartSummary: String {
        let total = CardioFormat.distance(km: weeks.reduce(0) { $0 + $1.distanceKm }, unit: distanceUnit)
        return "\(total) in \(weeks.count) weeks, from sessions with a distance."
    }

    /// The week a chart selection falls in.
    func week(containing date: Date?) -> CardioWeek? {
        guard let date else { return nil }
        return weeks.last { $0.start <= date } ?? weeks.first
    }

    /// Distance in the display unit, for the chart's y values.
    func distanceValue(_ week: CardioWeek) -> Double {
        distanceUnit.fromKilometers(week.distanceKm)
    }
}
