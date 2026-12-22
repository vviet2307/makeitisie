import Foundation

/// "vi.01": a 4-day Upper/Lower split built around dumbbell presses,
/// chest-supported rows, pulldowns and single-arm curls.
///
/// The research behind each choice is in the README ("The vi.01 program").
/// Exercises shared with `DefaultProgram` use the same name and definition, so
/// their history carries over when switching between the two.
public enum Vi01Program {
    public static let name = "vi.01"

    public static let document = ProgramDocument(
        name: name,
        notes: """
        Four rotating days: every muscle twice a week, about 10–12 hard sets a week for \
        chest, back and quads.

        Effort: stop each set with 1–2 good reps left and log that as RIR. When every set \
        reaches the top of its rep range, add weight.

        Curls: one set is both arms. Start with the weaker arm and match its reps with the \
        other. Log the weight of one dumbbell and the reps of one arm.

        Rows: close grip keeps the elbows by your sides (lats). Wide grip uses a horizontal \
        bar with the elbows flared (upper back).
        """,
        days: [upperA, lowerA, upperB, lowerB]
    )

    // MARK: - Days

    private static let upperA = ProgramDocument.DayEntry(
        name: "Upper A",
        muscleGroups: [.chest, .back, .shoulders, .triceps, .biceps],
        exercises: [
            entry("Flat Dumbbell Press", .chest, .dumbbell, .accessoryCompound, sets: 3, reps: 6...10),
            entry("Chest-Supported Row (Close Grip)", .back, .machine, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Lat Pulldown", .back, .cable, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Pec Fly", .chest, .machine, .isolation, sets: 2, reps: 10...15),
            entry("Lateral Raise", .shoulders, .dumbbell, .isolation, sets: 3, reps: 12...15),
            entry("Overhead Triceps Extension", .triceps, .cable, .isolation, sets: 3, reps: 10...15),
            entry("Single-Arm Preacher Curl", .biceps, .dumbbell, .isolation, sets: 3, reps: 8...12),
        ]
    )

    private static let lowerA = ProgramDocument.DayEntry(
        name: "Lower A",
        muscleGroups: [.quads, .hamstrings, .glutes, .calves],
        exercises: [
            entry("Hack Squat", .quads, .machine, .heavyCompound, sets: 3, reps: 6...10),
            entry("Romanian Deadlift", .hamstrings, .barbell, .heavyCompound, sets: 3, reps: 6...10),
            entry("Seated Leg Curl", .hamstrings, .machine, .isolation, sets: 3, reps: 10...15),
            entry("Leg Extension", .quads, .machine, .isolation, sets: 3, reps: 12...15),
            entry("Standing Calf Raise", .calves, .machine, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static let upperB = ProgramDocument.DayEntry(
        name: "Upper B",
        muscleGroups: [.chest, .back, .shoulders, .triceps, .biceps],
        exercises: [
            entry("Incline Dumbbell Press", .chest, .dumbbell, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Lat Pulldown", .back, .cable, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Chest-Supported Row (Wide Grip)", .back, .machine, .accessoryCompound, sets: 3, reps: 8...12),
            entry("Pec Fly", .chest, .machine, .isolation, sets: 2, reps: 10...15),
            entry("Lateral Raise", .shoulders, .dumbbell, .isolation, sets: 3, reps: 12...15),
            entry("Triceps Pushdown", .triceps, .cable, .isolation, sets: 3, reps: 10...15),
            entry("Hammer Curl", .biceps, .dumbbell, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static let lowerB = ProgramDocument.DayEntry(
        name: "Lower B",
        muscleGroups: [.quads, .hamstrings, .glutes, .calves],
        exercises: [
            entry("Leg Press", .quads, .machine, .accessoryCompound, sets: 3, reps: 10...15),
            entry("Seated Leg Curl", .hamstrings, .machine, .isolation, sets: 3, reps: 10...15),
            entry("Leg Extension", .quads, .machine, .isolation, sets: 3, reps: 12...15),
            entry("Standing Calf Raise", .calves, .machine, .isolation, sets: 3, reps: 10...15),
        ]
    )

    private static func entry(
        _ name: String,
        _ primaryMuscle: MuscleGroup,
        _ equipment: Equipment,
        _ category: ExerciseCategory,
        sets: Int,
        reps: ClosedRange<Int>
    ) -> ProgramDocument.ExerciseEntry {
        DefaultProgram.entry(name, primaryMuscle, equipment, category, sets: sets, reps: reps)
    }
}
