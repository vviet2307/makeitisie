import Foundation
import MakeitisieCore
import Observation
import SwiftData

/// Every finished workout, grouped by month, newest first.
@MainActor
@Observable
final class WorkoutHistoryViewModel {
    struct Month: Identifiable, Equatable {
        /// The month's first moment.
        let id: Date
        let workouts: [WorkoutRecord]
    }

    private(set) var months: [Month] = []
    private(set) var weightUnit: WeightUnit = .kg
    private(set) var hasLoaded = false
    private(set) var loadFailure: String?
    /// Bumped after each delete, for the delete haptic.
    private(set) var deletedCount = 0
    var deletion = PresentedItem<WorkoutRecord>()
    var errorAlert = ErrorAlert()

    private let history: WorkoutHistoryService
    private let settings: SettingsRepository
    private let calendar: Calendar

    init(services: AppServices, calendar: Calendar = .current) {
        history = services.history
        settings = services.settings
        self.calendar = calendar
    }

    func load() {
        do {
            weightUnit = try settings.current().weightUnit
            months = Self.months(of: try history.workouts(), calendar: calendar)
            loadFailure = nil
        } catch {
            loadFailure = error.localizedDescription
        }
        hasLoaded = true
    }

    func delete(_ workout: WorkoutRecord) {
        do {
            try history.delete(workout.id)
            deletedCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Keeps the order of `workouts`, newest first.
    static func months(of workouts: [WorkoutRecord], calendar: Calendar) -> [Month] {
        let grouped = Dictionary(grouping: workouts) { workout in
            calendar.dateInterval(of: .month, for: workout.startedAt)?.start ?? workout.startedAt
        }
        return grouped.keys.sorted(by: >).map { Month(id: $0, workouts: grouped[$0] ?? []) }
    }
}
