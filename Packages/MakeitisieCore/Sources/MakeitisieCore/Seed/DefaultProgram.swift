import Foundation

/// The built-in 4-day Upper/Lower split seeded on first launch.
///
/// Expressed as a `ProgramDocument` so seeding uses exactly the same import
/// path as user files, and so the seed doubles as the reference example of the
/// program format. Every field is written out explicitly (rest ranges and
/// increments resolved from `TrainingDefaults.evidenceBased`).
public enum DefaultProgram {
    public static let name = "Upper/Lower 4-Day"

    public static let document = ProgramDocument(
        name: name,
        notes: "Four rotating days. Double progression: work each lift up to the top of its "
            + "rep range on every set, then add weight. Rest ranges follow the evidence on "
            + "rest intervals; longer rest on heavy compounds keeps reps and load high.",
        days: [upperA, lowerA, upperB, lowerB]
    )

    // MARK: - Days

    private static let upperA = ProgramDocument.DayEntry(
        name: "Upper A",
        muscleGroups: [.chest, .back, .shoulders, .triceps, .biceps],
        exercises: [
            entry("Barbell Bench Press", .chest, .barbell, .heavyCompound, sets: 3, reps: 6...10),
            entry("Barbell Row", .back, .barbell, .heavyCompound, sets: 3, reps: 6...10),
            entry("Overhead Press", .shoulders, .barbell, .heavyCompound, sets: 3, reps: 6...10),
            entry("Lat Pulldown", .back, .cable, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Triceps Pushdown", .triceps, .cable, .isolation, sets: 3, reps: 10...15),
            entry("Dumbbell Curl", .biceps, .dumbbell, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static let lowerA = ProgramDocument.DayEntry(
        name: "Lower A",
        muscleGroups: [.quads, .hamstrings, .glutes, .calves, .core],
        exercises: [
            entry("Back Squat", .quads, .barbell, .heavyCompound, sets: 3, reps: 5...8),
            entry("Romanian Deadlift", .hamstrings, .barbell, .heavyCompound, sets: 3, reps: 6...10),
            entry("Leg Press", .quads, .machine, .accessoryCompound, sets: 3, reps: 10...15),
            entry("Lying Leg Curl", .hamstrings, .machine, .isolation, sets: 3, reps: 10...15),
            entry("Standing Calf Raise", .calves, .machine, .isolation, sets: 3, reps: 10...15),
            entry("Cable Crunch", .core, .cable, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static let upperB = ProgramDocument.DayEntry(
        name: "Upper B",
        muscleGroups: [.chest, .back, .shoulders, .triceps, .biceps],
        exercises: [
            entry("Incline Dumbbell Press", .chest, .dumbbell, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Seated Cable Row", .back, .cable, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Machine Shoulder Press", .shoulders, .machine, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Lateral Raise", .shoulders, .dumbbell, .isolation, sets: 3, reps: 12...15),
            entry("Face Pull", .shoulders, .cable, .isolation, sets: 3, reps: 12...15),
            entry("Overhead Triceps Extension", .triceps, .cable, .isolation, sets: 3, reps: 10...15),
            entry("Hammer Curl", .biceps, .dumbbell, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static let lowerB = ProgramDocument.DayEntry(
        name: "Lower B",
        muscleGroups: [.hamstrings, .glutes, .quads, .calves],
        exercises: [
            entry("Deadlift", .hamstrings, .barbell, .heavyCompound, sets: 3, reps: 4...6),
            entry("Bulgarian Split Squat", .quads, .dumbbell, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Hip Thrust", .glutes, .barbell, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Leg Extension", .quads, .machine, .isolation, sets: 3, reps: 12...15),
            entry("Seated Leg Curl", .hamstrings, .machine, .isolation, sets: 3, reps: 10...15),
            entry("Seated Calf Raise", .calves, .machine, .isolation, sets: 3, reps: 12...15),
        ]
    )

    // MARK: - Helpers

    /// A fully explicit exercise entry. Shared by the built-in programs.
    static func entry(
        _ name: String,
        _ primaryMuscle: MuscleGroup,
        _ equipment: Equipment,
        _ category: ExerciseCategory,
        sets: Int,
        reps: ClosedRange<Int>
    ) -> ProgramDocument.ExerciseEntry {
        let defaults = TrainingDefaults.evidenceBased
        return ProgramDocument.ExerciseEntry(
            name: name,
            primaryMuscle: primaryMuscle,
            equipment: equipment,
            category: category,
            sets: sets,
            repRange: RepRange(min: reps.lowerBound, max: reps.upperBound),
            restSeconds: defaults.restRange(for: category),
            loadIncrementKg: defaults.loadIncrementKg(for: category, primaryMuscle: primaryMuscle)
        )
    }
}
