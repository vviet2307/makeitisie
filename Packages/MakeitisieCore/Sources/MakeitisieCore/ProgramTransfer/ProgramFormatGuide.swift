import Foundation

/// A compact description of the program format, ready to paste into an AI
/// assistant together with your goals. The assistant's JSON reply can be
/// pasted straight back into the import screen.
///
/// Built from the same enums and validation limits the importer uses, so the
/// instructions can never drift from what the app accepts.
public enum ProgramFormatGuide {
    public static var aiPrompt: String {
        typealias Limits = ProgramDocumentValidator.Limits
        let defaults = TrainingDefaults.evidenceBased
        return """
        Design a training program for me in the Makeitisie program format (schemaVersion \
        \(ProgramDocument.currentSchemaVersion)). Reply with a single JSON object in one ```json code block.

        Format rules:
        - Top level: "format": "\(ProgramDocument.formatIdentifier)", "schemaVersion": \
        \(ProgramDocument.currentSchemaVersion), "name" (\(range(Limits.nameLength)) characters), \
        optional "notes", "days" (\(range(Limits.dayCount)) days, trained in rotation).
        - Each day: "name", optional "muscleGroups" (array), "exercises" (up to \
        \(Limits.exercisesPerDay.upperBound)).
        - Each exercise: "name", "primaryMuscle", "category", "sets" (\(range(Limits.sets)) working sets), \
        "repRange": {"min", "max"} (\(range(Limits.reps)) reps), optional "equipment", \
        optional "restSeconds": {"min", "target", "max"} (\(range(Limits.restSeconds)) s, min ≤ target ≤ max), \
        optional "loadIncrementKg" (\(Limits.loadIncrementKg.lowerBound)–\(Limits.loadIncrementKg.upperBound)).
        - primaryMuscle and muscleGroups values: \(values(MuscleGroup.self)).
        - category values: heavyCompound (squat, bench, deadlift, rows, presses), accessoryCompound \
        (lunges, pulldowns, machine presses), isolation (curls, raises, extensions).
        - equipment values: \(values(Equipment.self)).
        - An exercise name that repeats must keep the same primaryMuscle, category and equipment.
        - Omit restSeconds and loadIncrementKg to use evidence-based defaults: heavy compound \
        \(defaults.heavyCompoundRest.formatted), accessory compound \(defaults.accessoryCompoundRest.formatted), \
        isolation \(defaults.isolationRest.formatted); +\(number(defaults.lowerBodyCompoundIncrementKg)) kg for \
        lower-body compounds, +\(number(defaults.upperBodyIncrementKg)) kg otherwise.
        - Progression is double progression: when every set reaches the top of the rep range, the load goes up \
        by loadIncrementKg and reps restart at the bottom of the range.

        Example:
        ```json
        \(exampleJSON)
        ```
        """
    }

    /// A small valid document used in the prompt. Kept public so tests can
    /// verify that it imports.
    public static let example = ProgramDocument(
        name: "Full Body 2-Day",
        days: [
            .init(name: "Full Body A", exercises: [
                .init(
                    name: "Back Squat",
                    primaryMuscle: .quads,
                    equipment: .barbell,
                    category: .heavyCompound,
                    sets: 3,
                    repRange: RepRange(min: 5, max: 8)
                ),
                .init(
                    name: "Lateral Raise",
                    primaryMuscle: .shoulders,
                    equipment: .dumbbell,
                    category: .isolation,
                    sets: 3,
                    repRange: RepRange(min: 12, max: 15),
                    restSeconds: RestRange(min: 60, target: 75, max: 120)
                ),
            ]),
            .init(name: "Full Body B", exercises: [
                .init(
                    name: "Romanian Deadlift",
                    primaryMuscle: .hamstrings,
                    equipment: .barbell,
                    category: .heavyCompound,
                    sets: 3,
                    repRange: RepRange(min: 6, max: 10),
                    loadIncrementKg: 2.5
                ),
            ]),
        ]
    )

    private static var exampleJSON: String {
        guard let data = try? ProgramDocumentCodec.encode(example) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func values<T: CaseIterable & RawRepresentable>(_ type: T.Type) -> String
    where T.RawValue == String {
        T.allCases.map(\.rawValue).joined(separator: ", ")
    }

    private static func range(_ range: ClosedRange<Int>) -> String {
        "\(range.lowerBound)–\(range.upperBound)"
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
