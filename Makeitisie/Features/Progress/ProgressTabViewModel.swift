import Foundation
import MakeitisieCore
import Observation

/// The Progress tab: attendance calendar and stats, trained exercises and
/// the body-weight card.
@MainActor
@Observable
final class ProgressTabViewModel {
    private(set) var month: AttendanceMonth?
    private(set) var streaks = AttendanceStreaks(current: 0, best: 0)
    private(set) var week = WeekAttendance(done: 0, target: 0)
    private(set) var plannedWeekdays: Set<Int> = []
    private(set) var exercises: [TrainedExercise] = []
    private(set) var bodyWeight = BodyWeightTrend.make(samples: [])
    private(set) var weightUnit: WeightUnit = .kg
    private(set) var canShowPreviousMonth = false
    private(set) var canShowNextMonth = false
    /// Bumped after each saved mark, for a success haptic.
    private(set) var savedMarkCount = 0
    var marking = PresentedItem<AttendanceMarking>()
    var errorAlert = ErrorAlert()

    private var attendance: AttendanceCalendar?
    /// Start of the month on screen; `nil` until the first load shows the
    /// current month.
    private var displayedMonth: Date?
    private var today = Date.now

    private let progress: ProgressService
    private let bodyWeightSource: any BodyWeightSource
    private let settings: SettingsRepository
    private let calendar: Calendar

    init(services: AppServices, calendar: Calendar = .current) {
        self.progress = services.progress
        self.bodyWeightSource = services.bodyWeight
        self.settings = services.settings
        self.calendar = calendar
    }

    /// Reloads everything; keeps the month on screen.
    func load(now: Date = .now) {
        today = now
        do {
            let current = try settings.current()
            weightUnit = current.weightUnit
            plannedWeekdays = Set(current.plannedWeekdays)
            let attendance = try progress.attendanceCalendar()
            self.attendance = attendance
            streaks = attendance.streaks(today: now)
            week = attendance.week(containing: now)
            exercises = try progress.trainedExercises()
            bodyWeight = BodyWeightTrend.make(samples: try bodyWeightSource.samples(), calendar: calendar)
            showMonth(containing: displayedMonth ?? now)
        } catch {
            errorAlert.show(error)
        }
    }

    func showPreviousMonth() {
        guard canShowPreviousMonth, let displayedMonth,
              let previous = calendar.date(byAdding: .month, value: -1, to: displayedMonth) else { return }
        showMonth(containing: previous)
    }

    func showNextMonth() {
        guard canShowNextMonth, let displayedMonth,
              let next = calendar.date(byAdding: .month, value: 1, to: displayedMonth) else { return }
        showMonth(containing: next)
    }

    /// Opens the mark options for a tapped day (today or earlier).
    func select(_ day: AttendanceMonth.Day) {
        guard day.isMarkable else { return }
        do {
            marking.present(try progress.marking(on: day.date))
        } catch {
            errorAlert.show(error)
        }
    }

    func apply(_ mark: AttendanceMark, to marking: AttendanceMarking) {
        do {
            try progress.mark(mark, on: marking.date, today: Date.now)
            savedMarkCount += 1
            load()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Called after a weigh-in is logged from the card.
    func bodyWeightDidChange() {
        do {
            bodyWeight = BodyWeightTrend.make(samples: try bodyWeightSource.samples(), calendar: calendar)
        } catch {
            errorAlert.show(error)
        }
    }

    /// The latest weigh-in, to pre-fill the log sheet.
    var lastLoggedKilograms: Double? {
        bodyWeight.latest?.kg
    }

    private func showMonth(containing date: Date) {
        guard let attendance else { return }
        let currentMonth = calendar.dateInterval(of: .month, for: today)?.start ?? today
        // Never past the current month, never before the first tracked one.
        let target = min(max(date, attendance.firstMonth), today)
        month = attendance.month(containing: target, today: today)
        displayedMonth = month?.start
        if let start = month?.start {
            canShowPreviousMonth = start > attendance.firstMonth
            canShowNextMonth = start < currentMonth
        }
    }
}
