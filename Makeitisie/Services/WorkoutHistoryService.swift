import Foundation
import MakeitisieCore
import SwiftData

enum WorkoutHistoryError: LocalizedError, Equatable {
    case workoutMissing
    case setMissing
    case lastSet
    case notesTooLong(Int)

    var errorDescription: String? {
        switch self {
        case .workoutMissing: "This workout no longer exists."
        case .setMissing: "This set no longer exists."
        case .lastSet: "This is the workout's last set."
        case let .notesTooLong(limit): "Notes can be up to \(limit) characters."
        }
    }

    var recoverySuggestion: String? {
        self == .lastSet ? "Delete the whole workout instead." : nil
    }
}

/// Finished lift workouts: browse them, correct a mistyped set, add notes or
/// delete one.
///
/// Records, charts, the pre-fill and progression are always computed from
/// the stored sets, so a correction here fixes them all at once.
@MainActor
final class WorkoutHistoryService {
    static let notesMaxLength = 500

    private let context: ModelContext
    private let sessions: WorkoutSessionRepository
    private let attendance: AttendanceRepository

    init(context: ModelContext, sessions: WorkoutSessionRepository, attendance: AttendanceRepository) {
        self.context = context
        self.sessions = sessions
        self.attendance = attendance
    }

    /// Finished workouts, newest first.
    func workouts(limit: Int? = nil) throws -> [WorkoutRecord] {
        try sessions.finishedSessions(limit: limit).compactMap(WorkoutRecord.init)
    }

    func workout(_ id: PersistentIdentifier) throws -> WorkoutRecord {
        guard let record = WorkoutRecord(try session(id)) else { throw WorkoutHistoryError.workoutMissing }
        return record
    }

    /// Corrects a logged set. When it was done and the rest before it stay.
    func update(_ setID: PersistentIdentifier, in workoutID: PersistentIdentifier, weightKg: Double, reps: Int, rir: Int?) throws {
        let set = try loggedSet(setID, in: try session(workoutID))
        try WorkoutSessionService.validate(weightKg: weightKg, reps: reps, rir: rir)
        try context.saveChanges {
            set.weightKg = weightKg
            set.achievedReps = reps
            set.rir = rir
        }
    }

    /// Deletes one set, and its exercise once no sets are left. The user's
    /// last set can't go: an empty workout isn't a workout.
    func deleteSet(_ setID: PersistentIdentifier, in workoutID: PersistentIdentifier) throws {
        let session = try session(workoutID)
        let set = try loggedSet(setID, in: session)
        guard let sessionExercise = set.sessionExercise else { throw WorkoutHistoryError.setMissing }
        let isMine = set.performedBy == .me
        if isMine, session.sets.filter({ $0.performedBy == .me && $0.isCompleted }).count <= 1 {
            throw WorkoutHistoryError.lastSet
        }
        let siblings = sessionExercise.orderedSets.filter {
            $0.performedBy == set.performedBy && $0.persistentModelID != setID
        }
        let isExerciseEmpty = sessionExercise.sets.count == 1
        let remaining = session.orderedExercises.filter { $0.persistentModelID != sessionExercise.persistentModelID }
        try context.saveChanges {
            if isExerciseEmpty {
                context.delete(sessionExercise)
                remaining.renumber()
            } else {
                context.delete(set)
                for (index, sibling) in siblings.enumerated() where sibling.setIndex != index {
                    sibling.setIndex = index
                }
            }
        }
    }

    func updateNotes(_ notes: String, of workoutID: PersistentIdentifier) throws {
        let session = try session(workoutID)
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= Self.notesMaxLength else { throw WorkoutHistoryError.notesTooLong(Self.notesMaxLength) }
        guard trimmed != session.notes else { return }
        try context.saveChanges { session.notes = trimmed }
    }

    /// Deletes the workout with its sets. When it was the day's only
    /// workout, the day stops counting as a lift day. The program keeps its
    /// place in the rotation.
    func delete(_ workoutID: PersistentIdentifier) throws {
        let session = try session(workoutID)
        // The day `finish` marked: the start, even past midnight.
        let day = session.startedAt ?? session.date
        let others = try sessions.finishedSessions(startedOn: day).filter { $0.persistentModelID != workoutID }
        try context.saveChanges {
            context.delete(session)
            if others.isEmpty {
                try attendance.removeTraining(.lift, on: day)
            }
        }
    }

    // MARK: - Private

    /// Looks the workout up by id: a screen may outlive the workout it shows.
    private func session(_ id: PersistentIdentifier) throws -> WorkoutSession {
        guard let session = try sessions.finishedSession(id) else { throw WorkoutHistoryError.workoutMissing }
        return session
    }

    private func loggedSet(_ id: PersistentIdentifier, in session: WorkoutSession) throws -> LoggedSet {
        guard let set = session.sets.first(where: { $0.persistentModelID == id }), set.isCompleted else {
            throw WorkoutHistoryError.setMissing
        }
        return set
    }
}

/// A finished workout as values. Screens keep these instead of the models,
/// so a deleted workout can never be read by a view on its way out.
struct WorkoutRecord: Identifiable, Equatable {
    struct Entry: Identifiable, Equatable {
        let id: PersistentIdentifier
        let name: String
        let isBodyweight: Bool
        let sets: [SetEntry]
    }

    struct SetEntry: Identifiable, Equatable {
        let id: PersistentIdentifier
        /// 1-based, per person.
        let number: Int
        /// The exercise done, when it differs from the entry's: a swap after
        /// the first sets.
        let exerciseName: String?
        /// The Duo partner's name; `nil` for the user's sets.
        let partnerName: String?
        let isWarmup: Bool
        let weightKg: Double
        let reps: Int
        let rir: Int?
        let restBefore: TimeInterval?
        let restStatus: RestStatus?
    }

    let id: PersistentIdentifier
    let title: String
    let programName: String
    let startedAt: Date
    let endedAt: Date
    let notes: String
    let partnerName: String?
    let exercises: [Entry]

    var duration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }

    /// The user's working sets, like the finish summary.
    private var workingSets: [SetEntry] {
        exercises.flatMap(\.sets).filter { $0.partnerName == nil && !$0.isWarmup }
    }

    var setCount: Int { workingSets.count }

    var volumeKg: Double {
        workingSets.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
    }

    /// `nil` while the workout is still running.
    @MainActor
    init?(_ session: WorkoutSession) {
        guard let endedAt = session.endedAt else { return nil }
        let partnerName = session.partner?.name
        id = session.persistentModelID
        title = session.programDayName.isEmpty ? "Workout" : session.programDayName
        programName = session.programName
        startedAt = session.startedAt ?? session.date
        self.endedAt = endedAt
        notes = session.notes
        self.partnerName = partnerName
        exercises = session.orderedExercises.compactMap { sessionExercise in
            let sets = sessionExercise.orderedSets.filter(\.isCompleted)
            guard let first = sets.first else { return nil }
            let exercise = sessionExercise.exercise ?? first.exercise
            return Entry(
                id: sessionExercise.persistentModelID,
                name: exercise?.name ?? "Exercise",
                isBodyweight: exercise?.equipment == .bodyweight,
                sets: sets.map { set in
                    let isSwap = set.exercise != nil && set.exercise?.persistentModelID != exercise?.persistentModelID
                    return SetEntry(
                        id: set.persistentModelID,
                        number: set.setIndex + 1,
                        exerciseName: isSwap ? set.exercise?.name : nil,
                        partnerName: set.performedBy == .partner ? (partnerName ?? "Partner") : nil,
                        isWarmup: set.isWarmup,
                        weightKg: set.weightKg,
                        reps: set.achievedReps ?? 0,
                        rir: set.rir,
                        restBefore: set.restBefore,
                        restStatus: set.restStatus
                    )
                }
            )
        }
    }
}
