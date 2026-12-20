import Foundation
import Testing
@testable import MakeitisieCore

/// March 2026: the 1st is a Sunday. Planned days are Mon, Tue, Thu, Fri.
@Suite("Attendance tracker")
struct AttendanceStatsTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return calendar
    }()
    private let planned: Set<Int> = [2, 3, 5, 6]

    private func march(_ day: Int, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour)) ?? .distantPast
    }

    private func went(_ day: Int, _ kind: AttendanceKind = .lift) -> AttendanceRecord {
        AttendanceRecord(day: march(day), status: .went, kind: kind)
    }

    private func tracker(_ records: [AttendanceRecord], trackingStart: Date? = nil) -> AttendanceCalendar {
        AttendanceCalendar(
            records: records,
            plannedWeekdays: planned,
            trackingStart: trackingStart ?? march(2, hour: 9),
            weeklyTarget: 4,
            calendar: calendar
        )
    }

    /// Two weeks from Monday 2 March to Friday 13 March ("today").
    private var twoWeeks: [AttendanceRecord] {
        [
            went(2), went(3),
            AttendanceRecord(day: march(5), status: .rest),
            went(6, .both), went(7, .cardio),
            went(9), went(12),
        ]
    }

    @Test("Each day reads as trained, rest, missed, pending, planned, open or untracked")
    func dayStates() {
        let attendance = tracker(twoWeeks)
        let today = march(13, hour: 8)

        #expect(attendance.state(on: march(1), today: today) == .untracked)
        #expect(attendance.state(on: march(2), today: today) == .went(.lift))
        #expect(attendance.state(on: march(4), today: today) == .open)
        #expect(attendance.state(on: march(5), today: today) == .rest)
        #expect(attendance.state(on: march(6), today: today) == .went(.both))
        #expect(attendance.state(on: march(7), today: today) == .went(.cardio))
        #expect(attendance.state(on: march(10), today: today) == .missed)
        #expect(attendance.state(on: march(13), today: today) == .pending)
        #expect(attendance.state(on: march(14), today: today) == .open)
        #expect(attendance.state(on: march(16), today: today) == .planned)
    }

    @Test("Only a missed planned day breaks a streak; rest and unplanned days are skipped")
    func streaks() {
        let today = march(13, hour: 8)
        #expect(tracker(twoWeeks).streaks(today: today) == AttendanceStreaks(current: 1, best: 5))
        // Training today extends the current run; pending today never breaks it.
        #expect(tracker(twoWeeks + [went(13)]).streaks(today: today) == AttendanceStreaks(current: 2, best: 5))
        // Marking the missed Tuesday as rest joins the two runs.
        let rested = twoWeeks + [AttendanceRecord(day: march(10), status: .rest)]
        #expect(tracker(rested).streaks(today: today) == AttendanceStreaks(current: 6, best: 6))
        #expect(tracker([]).streaks(today: today) == AttendanceStreaks(current: 0, best: 0))
    }

    @Test("Marks before tracking started count and show from their month")
    func earlierMarks() {
        let earlier = AttendanceRecord(day: calendar.date(byAdding: .day, value: -2, to: march(1)) ?? march(1), status: .went)
        let attendance = tracker([earlier] + twoWeeks)
        #expect(attendance.streaks(today: march(13)).best == 6)
        #expect(attendance.firstMonth == calendar.date(from: DateComponents(year: 2026, month: 2, day: 1)))
        #expect(tracker(twoWeeks).firstMonth == march(1, hour: 0))
    }

    @Test("A trained mark wins over another mark on the same day; stored misses show as missed")
    func conflictingMarks() {
        let attendance = tracker([
            AttendanceRecord(day: march(2, hour: 7), status: .rest),
            went(2),
            AttendanceRecord(day: march(3, hour: 9), status: .went, kind: nil),
            AttendanceRecord(day: march(4), status: .missed),
        ])
        let today = march(13)
        #expect(attendance.state(on: march(2), today: today) == .went(.lift))
        #expect(attendance.state(on: march(3), today: today) == .went(.lift))
        #expect(attendance.state(on: march(4), today: today) == .missed)
    }

    @Test("This week counts gym days against the target, weeks starting on the calendar's first weekday")
    func week() {
        let attendance = tracker(twoWeeks)
        #expect(attendance.week(containing: march(13)) == WeekAttendance(done: 2, target: 4))
        #expect(attendance.week(containing: march(8)) == WeekAttendance(done: 4, target: 4))
        #expect(attendance.week(containing: march(8)).isTargetMet)
        // The next Monday belongs to the next week, not this one.
        #expect(tracker(twoWeeks + [went(16)]).week(containing: march(13)).done == 2)
    }

    @Test("The month grid starts on the first weekday and marks what can be edited")
    func monthGrid() throws {
        let month = try #require(tracker(twoWeeks).month(containing: march(20), today: march(13, hour: 8)))
        #expect(month.start == march(1, hour: 0))
        #expect(month.leadingBlanks == 6)
        #expect(month.days.count == 31)
        #expect(month.weekdaySymbols == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(month.wentCount == 6)
        #expect(month.missedCount == 1)

        let today = try #require(month.days.first { $0.isToday })
        #expect(today.number == 13)
        #expect(today.isMarkable)
        #expect(month.days[13].isMarkable == false)
        #expect(month.days[0].state == .untracked)
    }

    @Test("Weekdays are listed from the calendar's first weekday")
    func weekdayOrder() {
        #expect(calendar.orderedWeekdays == [2, 3, 4, 5, 6, 7, 1])
        var sundayFirst = calendar
        sundayFirst.firstWeekday = 1
        #expect(sundayFirst.orderedWeekdays == [1, 2, 3, 4, 5, 6, 7])
    }
}
