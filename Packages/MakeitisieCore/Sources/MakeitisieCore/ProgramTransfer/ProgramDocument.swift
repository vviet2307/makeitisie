import Foundation

/// The portable, versioned JSON representation of a training program.
///
/// This is the contract for programs designed outside the app (by hand or with
/// an AI). It is documented in `docs/PROGRAM_FORMAT.md` and
/// `docs/program.schema.json`. Optional fields fall back to `TrainingDefaults`
/// on import; exports always write every field explicitly.
public struct ProgramDocument: Codable, Equatable, Sendable {
    public static let formatIdentifier = "makeitisie.program"
    public static let currentSchemaVersion = 1

    /// Always `"makeitisie.program"`. Guards against importing unrelated JSON.
    public var format: String
    /// Bumped on breaking changes; older versions are migrated on import.
    public var schemaVersion: Int
    public var name: String
    public var notes: String?
    /// Ordered training days of the rotation (Day 1, Day 2, ...).
    public var days: [DayEntry]

    public init(name: String, notes: String? = nil, days: [DayEntry]) {
        self.format = Self.formatIdentifier
        self.schemaVersion = Self.currentSchemaVersion
        self.name = name
        self.notes = notes
        self.days = days
    }

    public var exerciseCount: Int {
        days.reduce(0) { $0 + $1.exercises.count }
    }

    /// Unique exercise names in first-appearance order.
    public var uniqueExerciseNames: [String] {
        var seen = Set<String>()
        return days
            .flatMap(\.exercises)
            .map(\.name)
            .filter { seen.insert(ExerciseNameKey.make($0)).inserted }
    }

    /// Trims surrounding whitespace from all free-text fields and drops empty notes.
    public func normalized() -> ProgramDocument {
        var copy = self
        copy.name = name.trimmedForDocument
        copy.notes = notes?.trimmedForDocument.nilIfEmpty
        copy.days = days.map { day in
            var day = day
            day.name = day.name.trimmedForDocument
            day.exercises = day.exercises.map { exercise in
                var exercise = exercise
                exercise.name = exercise.name.trimmedForDocument
                return exercise
            }
            return day
        }
        return copy
    }
}

extension ProgramDocument {
    public struct DayEntry: Codable, Equatable, Sendable {
        public var name: String
        /// Optional: derived from the exercises' primary muscles when omitted.
        public var muscleGroups: [MuscleGroup]?
        public var exercises: [ExerciseEntry]

        public init(name: String, muscleGroups: [MuscleGroup]? = nil, exercises: [ExerciseEntry]) {
            self.name = name
            self.muscleGroups = muscleGroups
            self.exercises = exercises
        }

        public var resolvedMuscleGroups: [MuscleGroup] {
            if let muscleGroups, !muscleGroups.isEmpty {
                return muscleGroups.uniquedPreservingOrder
            }
            return exercises.map(\.primaryMuscle).uniquedPreservingOrder
        }
    }

    public struct ExerciseEntry: Codable, Equatable, Sendable {
        public var name: String
        public var primaryMuscle: MuscleGroup
        /// Optional: defaults to `.other`.
        public var equipment: Equipment?
        public var category: ExerciseCategory
        /// Number of working sets.
        public var sets: Int
        public var repRange: RepRange
        /// Optional: defaults to the category's rest range.
        public var restSeconds: RestRange?
        /// Optional: defaults to +2.5 kg (upper body / isolation) or +5 kg (lower-body compounds).
        public var loadIncrementKg: Double?

        public init(
            name: String,
            primaryMuscle: MuscleGroup,
            equipment: Equipment? = nil,
            category: ExerciseCategory,
            sets: Int,
            repRange: RepRange,
            restSeconds: RestRange? = nil,
            loadIncrementKg: Double? = nil
        ) {
            self.name = name
            self.primaryMuscle = primaryMuscle
            self.equipment = equipment
            self.category = category
            self.sets = sets
            self.repRange = repRange
            self.restSeconds = restSeconds
            self.loadIncrementKg = loadIncrementKg
        }

        public var resolvedEquipment: Equipment { equipment ?? .other }

        public func resolvedRestRange(using defaults: TrainingDefaults) -> RestRange {
            restSeconds ?? defaults.restRange(for: category)
        }

        public func resolvedLoadIncrementKg(using defaults: TrainingDefaults) -> Double {
            loadIncrementKg ?? defaults.loadIncrementKg(for: category, primaryMuscle: primaryMuscle)
        }
    }
}

extension String {
    fileprivate var trimmedForDocument: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    fileprivate var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
