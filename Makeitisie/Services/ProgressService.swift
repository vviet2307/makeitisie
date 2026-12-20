import Foundation
import MakeitisieCore

/// A mark the user can set on a calendar day.
enum AttendanceMark: Hashable {
    case went(AttendanceKind)
    case rest
    /// Removes a manual mark: the day reads from the plan again.
    case clear
}

/// What a tapped calendar day can be marked as.
struct AttendanceMarking: Identifiable, Equatable {
    let date: Date
    let marks: [AttendanceMark]
    /// The day's mark came from a finished workout: it stays a gym day, and
    /// the only mark left is adding the other kind of training.
    let hasLoggedTraining: Bool

    var id: Date { date }
}

/// The Progress tab's reads: attendance, trained exercises and their
/// history, plus the attendance marks set from the calendar.
@MainActor
final class ProgressService {
    private let sessions: WorkoutSessionRepository
    private let attendance: AttendanceRepository
    private let settings: SettingsRepository
    private let calendar: Calendar

    init(
        sessions: WorkoutSessionRepository,
        attendance: AttendanceRepository,
        settings: SettingsRepository,
        calendar: Calendar = .current
    ) {
        self.sessions = sessions
        self.attendance = attendance
        self.settings = settings
        self.calendar = calendar
    }

    /// Stored marks read with the planned weekdays and weekly target.
    /// Tracking starts on the app's first launch: nothing before it is missed.
    func attendanceCalendar() throws -> AttendanceCalendar {
        let current = try settings.current()
        return AttendanceCalendar(
            records: try attendance.records(),
            plannedWeekdays: Set(current.plannedWeekdays),
            trackingStart: current.createdAt,
            weeklyTarget: current.weeklyGymTarget,
            calendar: calendar
        )
    }

    /// The marks offered for `date`. The current manual mark is left out,
    /// and "clear" is offered only when there is a manual mark to remove.
    func marking(on date: Date) throws -> AttendanceMarking {
        let entry = try attendance.entry(on: date)
        guard let entry else {
            return AttendanceMarking(date: date, marks: Self.manualMarks, hasLoggedTraining: false)
        }
        if entry.hasLoggedTraining {
            let marks: [AttendanceMark] = switch entry.kind ?? .lift {
            case .lift: [.went(.cardio)]
            case .cardio: [.went(.lift)]
            case .both: []
            }
            return AttendanceMarking(date: date, marks: marks, hasLoggedTraining: true)
        }
        let current = Self.currentMark(of: entry)
        let marks = Self.manualMarks.filter { $0 != current } + [.clear]
        return AttendanceMarking(date: date, marks: marks, hasLoggedTraining: false)
    }

    /// Saves `mark` on `date`; see `AttendanceRepository` for the rules.
    func mark(_ mark: AttendanceMark, on date: Date, today: Date = .now) throws {
        switch mark {
        case let .went(kind):
            try attendance.markWent(kind, on: date, today: today)
        case .rest:
            try attendance.markRest(on: date, today: today)
        case .clear:
            try attendance.clearMark(on: date)
        }
    }

    func trainedExercises() throws -> [TrainedExercise] {
        try sessions.trainedExercises()
    }

    /// Charts, rest statistics and history with records for one exercise.
    func progress(of exercise: Exercise) -> ExerciseProgress {
        ExerciseProgress.make(exerciseName: exercise.name, sessions: sessions.progressHistory(of: exercise))
    }

    private static let manualMarks: [AttendanceMark] = [.went(.lift), .went(.cardio), .went(.both), .rest]

    private static func currentMark(of entry: AttendanceDay) -> AttendanceMark? {
        switch entry.status {
        case .went: .went(entry.kind ?? .lift)
        case .rest: .rest
        case .missed: nil
        }
    }
}
