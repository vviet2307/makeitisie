import Foundation
import SwiftData

/// One gym session. Created when a workout is prepared; `startedAt` is set by
/// "Start workout" and `endedAt` by "Finish workout". A session with
/// `endedAt == nil` is the in-progress session restored on relaunch.
@Model
final class WorkoutSession {
    /// Calendar date the session belongs to (attendance, history grouping).
    var date: Date = Date.now
    var startedAt: Date?
    var endedAt: Date?
    var notes: String = ""
    var isDuo: Bool = false
    /// Snapshots so history stays readable after a program is edited or deleted.
    var programName: String = ""
    var programDayName: String = ""

    var programDay: ProgramDay?
    var partner: Partner?

    @Relationship(deleteRule: .cascade, inverse: \SessionExercise.session)
    var exercises: [SessionExercise] = []

    init(
        date: Date = .now,
        programName: String,
        programDayName: String,
        isDuo: Bool = false
    ) {
        self.date = date
        self.programName = programName
        self.programDayName = programDayName
        self.isDuo = isDuo
    }

    var orderedExercises: [SessionExercise] {
        exercises.sorted { $0.order < $1.order }
    }

    /// All set rows of the session in exercise and set order.
    var sets: [LoggedSet] {
        orderedExercises.flatMap(\.orderedSets)
    }

    var isFinished: Bool { endedAt != nil }

    /// Wall-clock duration; `nil` until the workout has started.
    func duration(asOf now: Date = .now) -> TimeInterval? {
        guard let startedAt else { return nil }
        return (endedAt ?? now).timeIntervalSince(startedAt)
    }
}
