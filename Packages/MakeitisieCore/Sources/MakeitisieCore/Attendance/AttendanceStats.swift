import Foundation

/// A stored attendance mark: logged training, or set by hand.
public struct AttendanceRecord: Equatable, Sendable {
    /// Any time on the day; only the calendar day counts.
    public var day: Date
    public var status: AttendanceStatus
    /// Only meaningful when `status == .went`.
    public var kind: AttendanceKind?

    public init(day: Date, status: AttendanceStatus, kind: AttendanceKind? = nil) {
        self.day = day
        self.status = status
        self.kind = kind
    }
}

/// How a calendar day reads in the attendance tracker.
public enum AttendanceDayState: Equatable, Sendable {
    /// Trained (logged, or marked by hand). `kind` defaults to lift.
    case went(AttendanceKind)
    /// Marked as a rest or skipped day: neutral, never breaks a streak.
    case rest
    /// A planned day in the past with no training and no rest mark.
    case missed
    /// Today is planned and not trained yet.
    case pending
    /// A planned day in the future.
    case planned
    /// Not planned and nothing logged: neutral.
    case open
    /// Before tracking started: never counts as missed.
    case untracked

    public var isWent: Bool {
        if case .went = self { return true }
        return false
    }
}

/// Current and best runs of gym days. Only a missed planned day breaks a
/// run; rest marks and days that weren't planned are skipped.
public struct AttendanceStreaks: Equatable, Sendable {
    public var current: Int
    public var best: Int

    public init(current: Int, best: Int) {
        self.current = current
        self.best = best
    }
}

/// "This week: 3 / 4"
public struct WeekAttendance: Equatable, Sendable {
    public var done: Int
    public var target: Int

    public init(done: Int, target: Int) {
        self.done = done
        self.target = target
    }

    public var isTargetMet: Bool { done >= target }
}

/// One month laid out for a 7-column grid starting on the calendar's first
/// weekday.
public struct AttendanceMonth: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        /// Start of the day.
        public var date: Date
        /// 1-based day of the month.
        public var number: Int
        public var state: AttendanceDayState
        public var isToday: Bool
        /// Today or earlier, so it can be marked by hand.
        public var isMarkable: Bool

        public var id: Date { date }
    }

    /// Start of the month's first day.
    public var start: Date
    /// Empty cells before day 1.
    public var leadingBlanks: Int
    public var days: [Day]
    /// Very short weekday names in grid order ("M", "T", …).
    public var weekdaySymbols: [String]

    public var wentCount: Int { days.filter(\.state.isWent).count }
    public var missedCount: Int { days.filter { $0.state == .missed }.count }
}

/// The attendance tracker's rules, over stored marks and the planned
/// weekdays.
///
/// "Missed" is derived, never stored: a planned weekday in the past with no
/// training and no rest mark. Days before tracking started (the app's
/// first launch) are never missed. Changing the planned weekdays re-reads
/// every day with the new plan.
public struct AttendanceCalendar: Sendable {
    public let calendar: Calendar
    /// Calendar weekday numbers (1 = Sunday … 7 = Saturday).
    public let plannedWeekdays: Set<Int>
    /// Start of the first day that can be missed.
    public let trackingStart: Date
    public let weeklyTarget: Int

    private let records: [Date: AttendanceRecord]

    public init(
        records: [AttendanceRecord],
        plannedWeekdays: Set<Int>,
        trackingStart: Date,
        weeklyTarget: Int,
        calendar: Calendar = .current
    ) {
        self.calendar = calendar
        self.plannedWeekdays = plannedWeekdays.filter { (1...7).contains($0) }
        self.trackingStart = calendar.startOfDay(for: trackingStart)
        self.weeklyTarget = Swift.max(0, weeklyTarget)
        var byDay: [Date: AttendanceRecord] = [:]
        for record in records {
            // A "went" mark wins over anything else stored for the same day.
            let day = calendar.startOfDay(for: record.day)
            if let existing = byDay[day], existing.status == .went, record.status != .went { continue }
            byDay[day] = record
        }
        self.records = byDay
    }

    public func isPlanned(_ date: Date) -> Bool {
        plannedWeekdays.contains(calendar.component(.weekday, from: date))
    }

    public func state(on date: Date, today: Date) -> AttendanceDayState {
        let day = calendar.startOfDay(for: date)
        let todayStart = calendar.startOfDay(for: today)
        if let record = records[day] {
            switch record.status {
            case .went: return .went(record.kind ?? .lift)
            case .rest: return .rest
            case .missed: return day <= todayStart ? .missed : .planned
            }
        }
        if day < trackingStart, day <= todayStart { return .untracked }
        guard isPlanned(day) else { return .open }
        if day < todayStart { return .missed }
        return day == todayStart ? .pending : .planned
    }

    /// Walks every day from the first tracked (or marked) day through today.
    public func streaks(today: Date) -> AttendanceStreaks {
        let todayStart = calendar.startOfDay(for: today)
        let earliest = ([trackingStart] + records.keys.filter { $0 <= todayStart }).min() ?? trackingStart
        var day = earliest
        var run = 0
        var best = 0
        while day <= todayStart {
            switch state(on: day, today: todayStart) {
            case .went:
                run += 1
                best = Swift.max(best, run)
            case .missed:
                run = 0
            case .rest, .pending, .planned, .open, .untracked:
                break
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return AttendanceStreaks(current: run, best: best)
    }

    /// Gym days in the week containing `today` against the weekly target.
    public func week(containing today: Date) -> WeekAttendance {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: today) else {
            return WeekAttendance(done: 0, target: weeklyTarget)
        }
        let done = records.filter { day, record in
            // `DateInterval.contains` includes the end: the next week's first day.
            record.status == .went && day >= interval.start && day < interval.end
        }.count
        return WeekAttendance(done: done, target: weeklyTarget)
    }

    /// The month containing `date`, laid out for a grid.
    public func month(containing date: Date, today: Date) -> AttendanceMonth? {
        guard let interval = calendar.dateInterval(of: .month, for: date),
              let dayCount = calendar.range(of: .day, in: .month, for: interval.start)?.count else { return nil }
        let todayStart = calendar.startOfDay(for: today)
        let firstWeekday = calendar.component(.weekday, from: interval.start)
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7

        let days = (0..<dayCount).compactMap { offset -> AttendanceMonth.Day? in
            guard let date = calendar.date(byAdding: .day, value: offset, to: interval.start) else { return nil }
            let day = calendar.startOfDay(for: date)
            return AttendanceMonth.Day(
                date: day,
                number: offset + 1,
                state: state(on: day, today: todayStart),
                isToday: day == todayStart,
                isMarkable: day <= todayStart
            )
        }
        return AttendanceMonth(
            start: interval.start,
            leadingBlanks: leadingBlanks,
            days: days,
            weekdaySymbols: orderedWeekdaySymbols()
        )
    }

    /// The first month the tracker can show: tracking start or the earliest
    /// mark, whichever is first.
    public var firstMonth: Date {
        let earliest = ([trackingStart] + records.keys).min() ?? trackingStart
        return calendar.dateInterval(of: .month, for: earliest)?.start ?? earliest
    }

    private func orderedWeekdaySymbols() -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return symbols }
        return calendar.orderedWeekdays.map { symbols[$0 - 1] }
    }
}

extension Calendar {
    /// Weekday numbers (1 = Sunday … 7 = Saturday) in display order,
    /// starting on the calendar's first weekday.
    public var orderedWeekdays: [Int] {
        (0..<7).map { (firstWeekday - 1 + $0) % 7 + 1 }
    }
}
