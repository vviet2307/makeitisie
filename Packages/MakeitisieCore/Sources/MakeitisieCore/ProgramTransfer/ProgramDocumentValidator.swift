import Foundation

/// One problem found in a program document, with a JSON-style path such as
/// `days[1].exercises[0].repRange`.
public struct ProgramValidationIssue: Equatable, Sendable, CustomStringConvertible {
    public let path: String
    public let message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }

    public var description: String {
        path.isEmpty ? message : "\(path): \(message)"
    }
}

/// Validates the semantic rules of a `ProgramDocument` that JSON decoding
/// cannot express (ranges, counts, consistency across days).
public enum ProgramDocumentValidator {
    public enum Limits {
        public static let nameLength = 1...80
        public static let notesMaxLength = 2_000
        public static let dayCount = 1...14
        public static let exercisesPerDay = 0...30
        public static let sets = 1...12
        public static let reps = 1...100
        public static let restSeconds = 15...900
        public static let loadIncrementKg = 0.25...50.0
    }

    public static func validate(_ document: ProgramDocument) -> [ProgramValidationIssue] {
        var issues: [ProgramValidationIssue] = []

        if document.format != ProgramDocument.formatIdentifier {
            issues.append(.init(path: "format", message: "Must be \"\(ProgramDocument.formatIdentifier)\"."))
        }
        if document.schemaVersion != ProgramDocument.currentSchemaVersion {
            issues.append(.init(
                path: "schemaVersion",
                message: "Must be \(ProgramDocument.currentSchemaVersion)."
            ))
        }
        issues += validateText(document.name, path: "name", label: "Program name")
        if let notes = document.notes, notes.count > Limits.notesMaxLength {
            issues.append(.init(path: "notes", message: "Must be at most \(Limits.notesMaxLength) characters."))
        }
        if !Limits.dayCount.contains(document.days.count) {
            issues.append(.init(
                path: "days",
                message: "Must contain \(Limits.dayCount.lowerBound)–\(Limits.dayCount.upperBound) days."
            ))
        }
        if !document.days.isEmpty, document.exerciseCount == 0 {
            issues.append(.init(path: "days", message: "The program needs at least one exercise."))
        }

        for (dayIndex, day) in document.days.enumerated() {
            issues += validate(day, path: "days[\(dayIndex)]")
        }
        issues += validateConsistentExerciseDefinitions(in: document)
        return issues
    }

    private static func validate(_ day: ProgramDocument.DayEntry, path: String) -> [ProgramValidationIssue] {
        var issues = validateText(day.name, path: "\(path).name", label: "Day name")
        if !Limits.exercisesPerDay.contains(day.exercises.count) {
            issues.append(.init(
                path: "\(path).exercises",
                message: "Must contain at most \(Limits.exercisesPerDay.upperBound) exercises."
            ))
        }
        for (index, exercise) in day.exercises.enumerated() {
            issues += validate(exercise, path: "\(path).exercises[\(index)]")
        }
        return issues
    }

    private static func validate(
        _ exercise: ProgramDocument.ExerciseEntry,
        path: String
    ) -> [ProgramValidationIssue] {
        var issues = validateText(exercise.name, path: "\(path).name", label: "Exercise name")

        if !Limits.sets.contains(exercise.sets) {
            issues.append(.init(
                path: "\(path).sets",
                message: "Must be between \(Limits.sets.lowerBound) and \(Limits.sets.upperBound)."
            ))
        }

        let reps = exercise.repRange
        if !Limits.reps.contains(reps.min) || !Limits.reps.contains(reps.max) || reps.min > reps.max {
            issues.append(.init(
                path: "\(path).repRange",
                message: "Needs 1 ≤ min ≤ max ≤ \(Limits.reps.upperBound) (got \(reps.min)–\(reps.max))."
            ))
        }

        if let rest = exercise.restSeconds {
            let boundsOK = Limits.restSeconds.contains(rest.min) && Limits.restSeconds.contains(rest.max)
            if !boundsOK || !rest.isValid {
                issues.append(.init(
                    path: "\(path).restSeconds",
                    message: "Needs \(Limits.restSeconds.lowerBound) ≤ min ≤ target ≤ max ≤ "
                        + "\(Limits.restSeconds.upperBound) seconds "
                        + "(got \(rest.min) / \(rest.target) / \(rest.max))."
                ))
            }
        }

        if let increment = exercise.loadIncrementKg {
            if !increment.isFinite || !Limits.loadIncrementKg.contains(increment) {
                issues.append(.init(
                    path: "\(path).loadIncrementKg",
                    message: "Must be between \(Limits.loadIncrementKg.lowerBound) "
                        + "and \(Limits.loadIncrementKg.upperBound) kg."
                ))
            }
        }
        return issues
    }

    private static func validateText(_ text: String, path: String, label: String) -> [ProgramValidationIssue] {
        let length = text.trimmingCharacters(in: .whitespacesAndNewlines).count
        guard Limits.nameLength.contains(length) else {
            return [.init(
                path: path,
                message: "\(label) must be \(Limits.nameLength.lowerBound)–\(Limits.nameLength.upperBound) characters."
            )]
        }
        return []
    }

    /// The same exercise name must describe the same movement everywhere in a
    /// file, because exercises are matched to the library (and history) by name.
    private static func validateConsistentExerciseDefinitions(
        in document: ProgramDocument
    ) -> [ProgramValidationIssue] {
        struct Definition: Equatable {
            let primaryMuscle: MuscleGroup
            let category: ExerciseCategory
            let equipment: Equipment
        }

        var firstSeen: [String: (definition: Definition, path: String)] = [:]
        var issues: [ProgramValidationIssue] = []

        for (dayIndex, day) in document.days.enumerated() {
            for (exerciseIndex, exercise) in day.exercises.enumerated() {
                let path = "days[\(dayIndex)].exercises[\(exerciseIndex)]"
                let key = ExerciseNameKey.make(exercise.name)
                let definition = Definition(
                    primaryMuscle: exercise.primaryMuscle,
                    category: exercise.category,
                    equipment: exercise.resolvedEquipment
                )
                if let existing = firstSeen[key] {
                    if existing.definition != definition {
                        issues.append(.init(
                            path: path,
                            message: "\"\(exercise.name)\" is defined differently at \(existing.path) "
                                + "(primaryMuscle, category and equipment must match)."
                        ))
                    }
                } else {
                    firstSeen[key] = (definition, path)
                }
            }
        }
        return issues
    }
}
