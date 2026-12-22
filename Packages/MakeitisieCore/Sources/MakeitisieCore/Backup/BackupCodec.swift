import Foundation

/// Why a backup can't be read.
public enum BackupError: LocalizedError, Equatable, Sendable {
    case tooLarge
    case notABackup
    case newerVersion(Int)
    /// The file is a backup, but something in it is broken.
    case damaged(String)

    public var errorDescription: String? {
        switch self {
        case .tooLarge: "This file is too large to be a Makeitisie backup."
        case .notABackup: "This file isn't a Makeitisie backup."
        case .newerVersion: "This backup was made with a newer version of Makeitisie."
        case let .damaged(detail): "This backup is damaged: \(detail)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .tooLarge, .notABackup: "Choose a file made with Settings › Back up now."
        case .newerVersion: "Update the app, then restore it."
        case .damaged: "Nothing on this iPhone was changed. Try another backup."
        }
    }
}

/// Reads and writes backup files, and refuses broken ones before anything
/// on the device is touched.
public enum BackupCodec {
    /// Years of heavy use stay far below this.
    public static let maximumByteCount = 64 * 1_024 * 1_024

    public static func encode(_ document: BackupDocument) throws -> Data {
        // Dates use the encoder's default, seconds as a Double, which comes
        // back exactly; text dates would lose fractions of a second.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(document)
    }

    public static func decode(_ data: Data) throws(BackupError) -> BackupDocument {
        guard data.count <= maximumByteCount else { throw .tooLarge }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data),
              header.format == BackupDocument.formatIdentifier else { throw .notABackup }
        guard header.version <= BackupDocument.currentVersion else { throw .newerVersion(header.version) }
        let document: BackupDocument
        do {
            document = try decoder.decode(BackupDocument.self, from: data)
        } catch {
            throw .damaged(describe(error))
        }
        try validate(document)
        return document
    }

    /// The format and version, readable even when the rest isn't.
    private struct Header: Decodable {
        let format: String
        let version: Int
    }

    private static func describe(_ error: any Error) -> String {
        let context: DecodingError.Context? = switch error as? DecodingError {
        case let .typeMismatch(_, context), let .valueNotFound(_, context), let .keyNotFound(_, context), let .dataCorrupted(context):
            context
        default:
            nil
        }
        let path = context?.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".") ?? ""
        return path.isEmpty ? "it can't be read." : "\(path) can't be read."
    }
}

// MARK: - Validation

extension BackupCodec {
    /// Checks what the app relies on: every id exists once, every reference
    /// points at something, and ranges and numbers make sense.
    static func validate(_ document: BackupDocument) throws(BackupError) {
        let exercises = try uniqueIDs(document.exercises.map(\.id), "exercise")
        let days = try uniqueIDs(document.programs.flatMap { $0.days.map(\.id) }, "program day")
        let slots = try uniqueIDs(document.programs.flatMap { $0.days.flatMap { $0.slots.map(\.id) } }, "planned exercise")
        let partners = try uniqueIDs(document.partners.map(\.id), "partner")
        let foods = try uniqueIDs(document.savedFoods.map(\.id), "saved food")

        try validate(document.settings)
        for program in document.programs {
            guard program.nextDayIndex >= 0 else { throw .damaged("a program's next day is negative.") }
            for slot in program.days.flatMap(\.slots) {
                try check(slot.exerciseID, in: exercises, "exercise")
                try validate(repRange: slot.repRange, restRange: slot.restRange, increment: slot.loadIncrementKg)
                guard SetLoggingLimits.setsPerExercise.contains(slot.targetSets) else {
                    throw .damaged("a planned exercise has \(slot.targetSets) sets.")
                }
            }
        }
        for workout in document.workouts {
            guard workout.endedAt >= workout.startedAt ?? workout.endedAt else {
                throw .damaged("a workout ends before it starts.")
            }
            try check(workout.programDayID, in: days, "program day")
            try check(workout.partnerID, in: partners, "partner")
            for exercise in workout.exercises {
                try check(exercise.exerciseID, in: exercises, "exercise")
                try check(exercise.slotID, in: slots, "planned exercise")
                try validate(repRange: exercise.repRange, restRange: exercise.restRange, increment: exercise.loadIncrementKg)
                for set in exercise.sets {
                    try check(set.exerciseID, in: exercises, "exercise")
                    try check(set.partnerID, in: partners, "partner")
                    try validate(set)
                }
            }
        }
        for session in document.cardioSessions where session.endedAt < session.startedAt {
            throw .damaged("a cardio session ends before it starts.")
        }
        for entry in document.bodyWeights where !BodyWeightRules.isValid(entry.kg) {
            throw .damaged("a weigh-in is out of range.")
        }
        for food in document.foodEntries {
            try check(food.savedFoodID, in: foods, "saved food")
        }
    }

    private static func validate(_ settings: BackupDocument.Settings) throws(BackupError) {
        guard settings.heavyCompoundRest.isValid, settings.accessoryCompoundRest.isValid, settings.isolationRest.isValid else {
            throw .damaged("a default rest range isn't valid.")
        }
        guard settings.plannedWeekdays.allSatisfy((1...7).contains) else {
            throw .damaged("a planned day isn't a weekday.")
        }
        guard settings.weightStepKg > 0 else { throw .damaged("the weight step is zero.") }
        let day = 0..<(24 * 60)
        guard day.contains(settings.gymReminderMinuteOfDay), day.contains(settings.proteinReminderMinuteOfDay) else {
            throw .damaged("a reminder time isn't a time of day.")
        }
    }

    private static func validate(repRange: RepRange, restRange: RestRange, increment: Double) throws(BackupError) {
        guard repRange.isValid else { throw .damaged("a rep range isn't valid.") }
        guard restRange.isValid else { throw .damaged("a rest range isn't valid.") }
        guard increment >= 0 else { throw .damaged("a load increment is negative.") }
    }

    private static func validate(_ set: BackupDocument.WorkoutSet) throws(BackupError) {
        guard (0...WeightStepper.maximumKilograms).contains(set.weightKg) else {
            throw .damaged("a set's weight is out of range.")
        }
        guard set.index >= 0, set.targetReps >= 0, set.achievedReps.map(SetLoggingLimits.reps.contains) ?? true else {
            throw .damaged("a set's reps are out of range.")
        }
    }

    private static func uniqueIDs(_ ids: [Int], _ name: String) throws(BackupError) -> Set<Int> {
        let unique = Set(ids)
        guard unique.count == ids.count else { throw .damaged("two entries share one \(name) id.") }
        return unique
    }

    private static func check(_ id: Int?, in known: Set<Int>, _ name: String) throws(BackupError) {
        guard let id, !known.contains(id) else { return }
        throw .damaged("it points at a missing \(name).")
    }
}
