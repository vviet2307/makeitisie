import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Backup file")
struct BackupCodecTests {
    /// Fractions of a second must survive: rests are matched by exact dates.
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000.123_456)

    private var rest: RestRange { RestRange(min: 120, target: 180, max: 240) }

    private var settings: BackupDocument.Settings {
        BackupDocument.Settings(
            createdAt: start, appearance: "dark", weightUnit: "kg", weightStepKg: 2.5,
            upperBodyIncrementKg: 2.5, lowerBodyCompoundIncrementKg: 5,
            heavyCompoundRest: rest, accessoryCompoundRest: rest, isolationRest: rest,
            weeklyGymTarget: 4, plannedWeekdays: [2, 3, 5, 6], weeklyCardioTargetMinutes: 150, dailyStepGoal: 8_000,
            birthYear: 1995, sex: nil, heightCm: 181.5, maxHeartRateOverride: nil, cardioKcalAddBack: 0.5,
            restNotificationsEnabled: true, gymReminderEnabled: true, gymReminderMinuteOfDay: 1_050,
            proteinReminderEnabled: false, proteinReminderMinuteOfDay: 1_200
        )
    }

    private func document() -> BackupDocument {
        var document = BackupDocument(createdAt: start, appVersion: "1.0.0", settings: settings)
        document.exercises = [.init(
            id: 0, name: "Bench Press", primaryMuscle: "chest", equipment: "barbell",
            category: "heavyCompound", isArchived: false, createdAt: start
        )]
        let slot = BackupDocument.Slot(
            id: 0, exerciseID: 0, targetSets: 3, repRange: RepRange(min: 6, max: 10), restRange: rest, loadIncrementKg: 2.5
        )
        document.programs = [.init(
            name: "Upper/Lower", notes: "Cut", isActive: true, nextDayIndex: 0, createdAt: start,
            days: [.init(id: 0, name: "Upper A", muscleGroups: ["chest"], slots: [slot])]
        )]
        document.partners = [.init(id: 0, name: "Alex", keepsHistory: true, createdAt: start)]
        let set = BackupDocument.WorkoutSet(
            index: 0, exerciseID: 0, partnerID: nil, performedBy: "me", isWarmup: false, weightKg: 61.234_969_95,
            targetReps: 8, achievedReps: 8, rir: 2, setDuration: 33.3, restBefore: 187.25, restStatus: "inRange",
            completedAt: start.addingTimeInterval(60.5)
        )
        document.workouts = [.init(
            date: start, startedAt: start, endedAt: start.addingTimeInterval(3_600), notes: "Good one", isDuo: true,
            programName: "Upper/Lower", programDayName: "Upper A", programDayID: 0, partnerID: 0,
            exercises: [.init(
                exerciseID: 0, slotID: 0, repRange: RepRange(min: 6, max: 10), restRange: rest,
                loadIncrementKg: 2.5, isSessionSwap: false, sets: [set]
            )]
        )]
        document.savedFoods = [.init(
            id: 0, name: "Skyr", kcal: 120, proteinG: 20.5, fatG: 0.4, createdAt: start, lastUsedAt: start, useCount: 3
        )]
        document.foodEntries = [.init(loggedAt: start, name: "Skyr", kcal: 120, proteinG: 20.5, fatG: 0.4, savedFoodID: 0)]
        document.bodyWeights = [.init(date: start, kg: 82.4, source: "manual")]
        return document
    }

    private func error(_ change: (inout BackupDocument) -> Void) throws -> BackupError? {
        var changed = document()
        change(&changed)
        let data = try BackupCodec.encode(changed)
        do throws(BackupError) {
            _ = try BackupCodec.decode(data)
            return nil
        } catch {
            return error
        }
    }

    @Test("A backup reads back exactly, down to fractions of a second and gram")
    func roundTrip() throws {
        let original = document()
        #expect(try BackupCodec.decode(BackupCodec.encode(original)) == original)
    }

    @Test("Files that aren't backups, or come from a newer app, are refused by name")
    func wrongFiles() throws {
        #expect(throws: BackupError.notABackup) { try BackupCodec.decode(Data("not json".utf8)) }
        #expect(throws: BackupError.notABackup) { try BackupCodec.decode(Data(#"{"format":"makeitisie.program","version":1}"#.utf8)) }
        #expect(throws: BackupError.newerVersion(2)) {
            // Only the header has to be readable to say why.
            try BackupCodec.decode(Data(#"{"format":"makeitisie.backup","version":2,"future":true}"#.utf8))
        }
        #expect(throws: BackupError.self) {
            try BackupCodec.decode(Data(#"{"format":"makeitisie.backup","version":1}"#.utf8))
        }
    }

    @Test("A cut-off file is refused")
    func truncated() throws {
        let data = try BackupCodec.encode(document())
        #expect(throws: BackupError.self) { try BackupCodec.decode(data.prefix(data.count / 2)) }
    }

    @Test("Broken references and impossible values are refused before anything is restored")
    func damaged() throws {
        #expect(try error { _ in } == nil)
        let breakages: [(inout BackupDocument) -> Void] = [
            { $0.exercises = [] },
            { $0.exercises.append($0.exercises[0]) },
            { $0.partners = [] },
            { $0.savedFoods = [] },
            { $0.programs = [] },
            { $0.workouts[0].endedAt = .distantPast },
            { $0.workouts[0].exercises[0].sets[0].weightKg = -1 },
            { $0.workouts[0].exercises[0].sets[0].achievedReps = 5_000 },
            { $0.workouts[0].exercises[0].repRange = RepRange(min: 10, max: 6) },
            { $0.workouts[0].exercises[0].restRange = RestRange(min: 0, target: 0, max: 0) },
            { $0.programs[0].nextDayIndex = -1 },
            { $0.programs[0].days[0].slots[0].targetSets = 0 },
            { $0.bodyWeights[0].kg = 4 },
            { $0.settings.plannedWeekdays = [8] },
            { $0.settings.weightStepKg = 0 },
            { $0.settings.gymReminderMinuteOfDay = 1_440 },
        ]
        for (index, breakage) in breakages.enumerated() {
            let result = try error(breakage)
            guard case .damaged = result else {
                Issue.record("Breakage \(index) gave \(String(describing: result))")
                continue
            }
        }
    }

    @Test("The restore confirmation says what is inside")
    func contents() {
        #expect(document().contentsDescription == "1 workout, 1 program, 1 weigh-in and 1 food entry")
        #expect(BackupDocument(createdAt: start, appVersion: "1", settings: settings).contentsDescription
            == "No workouts, food or weigh-ins yet")
    }
}
