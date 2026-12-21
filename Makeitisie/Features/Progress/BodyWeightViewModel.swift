import Foundation
import MakeitisieCore
import Observation

/// Body-weight detail: the chart's time range, stats and the weigh-in list.
@MainActor
@Observable
final class BodyWeightViewModel {
    enum Range: String, CaseIterable, Identifiable {
        case oneMonth = "1M"
        case threeMonths = "3M"
        case sixMonths = "6M"
        case all = "All"

        var id: Self { self }

        /// `nil` shows everything.
        var months: Int? {
            switch self {
            case .oneMonth: 1
            case .threeMonths: 3
            case .sixMonths: 6
            case .all: nil
            }
        }
    }

    var range: Range = .threeMonths
    private(set) var trend = BodyWeightTrend.make(samples: [])
    private(set) var weightUnit: WeightUnit = .kg
    /// Bumped after each successful delete, for the delete haptic.
    private(set) var deletedCount = 0
    var errorAlert = ErrorAlert()

    private let source: any BodyWeightSource
    private let settings: SettingsRepository
    private let calendar: Calendar

    init(services: AppServices, calendar: Calendar = .current) {
        self.source = services.bodyWeight
        self.settings = services.settings
        self.calendar = calendar
    }

    func load() {
        do {
            weightUnit = try settings.current().weightUnit
            trend = BodyWeightTrend.make(samples: try source.samples(), calendar: calendar)
        } catch {
            errorAlert.show(error)
        }
    }

    /// Days in the chart's range, oldest first.
    func visibleDays(now: Date = .now) -> [BodyWeightTrend.Day] {
        guard let months = range.months,
              let start = calendar.date(byAdding: .month, value: -months, to: calendar.startOfDay(for: now)) else {
            return trend.days
        }
        return trend.days(since: start)
    }

    /// Every weigh-in, newest first.
    var entries: [BodyWeightTrend.Day] {
        trend.days.reversed()
    }

    var lastLoggedKilograms: Double? {
        trend.latest?.kg
    }

    func delete(_ day: BodyWeightTrend.Day) {
        do {
            try source.delete(on: day.date)
            deletedCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }
}
