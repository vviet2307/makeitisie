import Foundation
import MakeitisieCore
import SwiftData

enum RestoreError: LocalizedError, Equatable {
    case sessionInProgress

    var errorDescription: String? { "A workout or cardio session is in progress." }
    var recoverySuggestion: String? { "Finish or discard it, then restore the backup." }
}

/// Writes everything the app stores to one file, and replaces everything
/// with what such a file holds.
///
/// A restore is one save: it either applies completely or changes nothing.
/// Views holding models must be off screen while it runs, which
/// `RestoreCoordinator` takes care of.
@MainActor
final class BackupService {
    private static let lastBackupKey = "backup.lastExportedAt"

    private let context: ModelContext
    private let settings: SettingsRepository
    private let sessions: WorkoutSessionRepository
    private let cardio: CardioRepository
    private let defaults: UserDefaults

    init(
        context: ModelContext,
        settings: SettingsRepository,
        sessions: WorkoutSessionRepository,
        cardio: CardioRepository,
        defaults: UserDefaults
    ) {
        self.context = context
        self.settings = settings
        self.sessions = sessions
        self.cardio = cardio
        self.defaults = defaults
    }

    /// When a backup was last saved to a file from this iPhone.
    var lastBackupAt: Date? {
        defaults.object(forKey: Self.lastBackupKey) as? Date
    }

    func recordBackup(at date: Date = .now) {
        defaults.set(date, forKey: Self.lastBackupKey)
    }

    /// The backup file's contents. Read back before it is handed over, so a
    /// file that couldn't be restored is never saved as a backup.
    func makeBackup(now: Date = .now, appVersion: String = AppVersion.current) throws -> Data {
        let data = try BackupCodec.encode(try makeDocument(now: now, appVersion: appVersion))
        _ = try BackupCodec.decode(data)
        return data
    }

    /// Replaces everything stored with `document`, in one save.
    func restore(_ document: BackupDocument) throws {
        guard try sessions.activeSession() == nil, try cardio.activeSession() == nil else {
            throw RestoreError.sessionInProgress
        }
        let current = try settings.current()
        try context.saveChanges {
            try deleteEverything()
            BackupImporter(context: context).insert(document, updating: current)
        }
    }

    // MARK: - Private

    /// Everything except the settings record, which is updated in place: the
    /// app observes that one object from launch.
    private func deleteEverything() throws {
        // Owners first: their cascades take the rows they own along.
        try deleteAll(WorkoutSession.self)
        try deleteAll(CardioSession.self)
        try deleteAll(Program.self)
        try deleteAll(FoodEntry.self)
        try deleteAll(SavedFood.self)
        try deleteAll(NutritionTargets.self)
        try deleteAll(BodyWeightEntry.self)
        try deleteAll(AttendanceDay.self)
        try deleteAll(StepEntry.self)
        try deleteAll(Partner.self)
        try deleteAll(Exercise.self)
    }

    private func deleteAll<Model: PersistentModel>(_ type: Model.Type) throws {
        for model in try context.fetch(FetchDescriptor<Model>()) {
            context.delete(model)
        }
    }

    private func makeDocument(now: Date, appVersion: String) throws -> BackupDocument {
        var document = BackupDocument(createdAt: now, appVersion: appVersion, settings: try settings.current().backup)

        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.createdAt)]))
        let exerciseIDs = Self.ids(exercises)
        document.exercises = exercises.enumerated().map { id, exercise in
            BackupDocument.Exercise(
                id: id,
                name: exercise.name,
                primaryMuscle: exercise.primaryMuscleRaw,
                equipment: exercise.equipmentRaw,
                category: exercise.categoryRaw,
                isArchived: exercise.isArchived,
                createdAt: exercise.createdAt
            )
        }

        let programs = try context.fetch(FetchDescriptor<Program>(sortBy: [SortDescriptor(\.createdAt)]))
        let dayIDs = Self.ids(programs.flatMap(\.orderedDays))
        let slotIDs = Self.ids(programs.flatMap(\.orderedDays).flatMap(\.orderedExercises))
        document.programs = programs.map { program in
            BackupDocument.Program(
                name: program.name,
                notes: program.notes,
                isActive: program.isActive,
                nextDayIndex: program.nextDayIndex,
                createdAt: program.createdAt,
                days: program.orderedDays.compactMap { day in
                    guard let id = dayIDs[day.persistentModelID] else { return nil }
                    return BackupDocument.ProgramDay(
                        id: id,
                        name: day.name,
                        muscleGroups: day.muscleGroupsRaw,
                        slots: day.orderedExercises.compactMap { slot in
                            guard let id = slotIDs[slot.persistentModelID] else { return nil }
                            return BackupDocument.Slot(
                                id: id,
                                exerciseID: slot.exercise.flatMap { exerciseIDs[$0.persistentModelID] },
                                targetSets: slot.targetSets,
                                repRange: slot.repRange,
                                restRange: slot.restRange,
                                loadIncrementKg: slot.loadIncrementKg
                            )
                        }
                    )
                }
            )
        }

        let partners = try context.fetch(FetchDescriptor<Partner>(sortBy: [SortDescriptor(\.createdAt)]))
        let partnerIDs = Self.ids(partners)
        document.partners = partners.enumerated().map { id, partner in
            BackupDocument.Partner(id: id, name: partner.name, keepsHistory: partner.keepsHistory, createdAt: partner.createdAt)
        }

        document.workouts = try sessions.finishedSessions().compactMap { session in
            guard let endedAt = session.endedAt else { return nil }
            return BackupDocument.Workout(
                date: session.date,
                startedAt: session.startedAt,
                // A clock set back mid-workout can end one before it started.
                endedAt: max(endedAt, session.startedAt ?? endedAt),
                notes: session.notes,
                isDuo: session.isDuo,
                programName: session.programName,
                programDayName: session.programDayName,
                programDayID: session.programDay.flatMap { dayIDs[$0.persistentModelID] },
                partnerID: session.partner.flatMap { partnerIDs[$0.persistentModelID] },
                exercises: session.orderedExercises.map { exercise in
                    BackupDocument.WorkoutExercise(
                        exerciseID: exercise.exercise.flatMap { exerciseIDs[$0.persistentModelID] },
                        slotID: exercise.plannedExercise.flatMap { slotIDs[$0.persistentModelID] },
                        repRange: exercise.repRange,
                        restRange: exercise.restRange,
                        loadIncrementKg: exercise.loadIncrementKg,
                        isSessionSwap: exercise.isSessionSwap,
                        sets: exercise.orderedSets.map { set in
                            BackupDocument.WorkoutSet(
                                index: set.setIndex,
                                exerciseID: set.exercise.flatMap { exerciseIDs[$0.persistentModelID] },
                                partnerID: set.partner.flatMap { partnerIDs[$0.persistentModelID] },
                                performedBy: set.performedByRaw,
                                isWarmup: set.isWarmup,
                                weightKg: set.weightKg,
                                targetReps: set.targetReps,
                                achievedReps: set.achievedReps,
                                rir: set.rir,
                                setDuration: set.setDuration,
                                restBefore: set.restBefore,
                                restStatus: set.restStatusRaw,
                                completedAt: set.completedAt
                            )
                        }
                    )
                }
            )
        }

        document.cardioSessions = try cardio.finishedSessions().compactMap { session in
            guard let endedAt = session.endedAt else { return nil }
            return BackupDocument.CardioSession(
                type: session.typeRaw,
                startedAt: session.startedAt,
                endedAt: max(endedAt, session.startedAt),
                distanceKm: session.distanceKm,
                avgHeartRate: session.avgHeartRate,
                rpe: session.rpe,
                speedKmh: session.speedKmh,
                inclinePercent: session.inclinePercent,
                level: session.level,
                estimatedKcal: session.estimatedKcal,
                notes: session.notes,
                intervals: session.intervalPlan.map {
                    .init(workSeconds: $0.workSeconds, restSeconds: $0.restSeconds, rounds: $0.rounds)
                }
            )
        }

        document.bodyWeights = try context.fetch(FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date)]))
            .map { .init(date: $0.date, kg: $0.kg, source: $0.sourceRaw) }
        document.attendance = try context.fetch(FetchDescriptor<AttendanceDay>(sortBy: [SortDescriptor(\.day)]))
            .map { .init(day: $0.day, status: $0.statusRaw, kind: $0.kindRaw, isManual: $0.isManual) }
        document.steps = try context.fetch(FetchDescriptor<StepEntry>(sortBy: [SortDescriptor(\.day)]))
            .map { .init(day: $0.day, steps: $0.steps, source: $0.sourceRaw, updatedAt: $0.updatedAt) }

        let foods = try context.fetch(FetchDescriptor<SavedFood>(sortBy: [SortDescriptor(\.createdAt)]))
        let foodIDs = Self.ids(foods)
        document.savedFoods = foods.enumerated().map { id, food in
            BackupDocument.SavedFood(
                id: id,
                name: food.name,
                kcal: food.kcal,
                proteinG: food.proteinG,
                fatG: food.fatG,
                createdAt: food.createdAt,
                lastUsedAt: food.lastUsedAt,
                useCount: food.useCount
            )
        }
        document.foodEntries = try context.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.loggedAt)])).map { entry in
            BackupDocument.FoodEntry(
                loggedAt: entry.loggedAt,
                name: entry.name,
                kcal: entry.kcal,
                proteinG: entry.proteinG,
                fatG: entry.fatG,
                savedFoodID: entry.savedFood.flatMap { foodIDs[$0.persistentModelID] }
            )
        }
        document.targets = try context.fetch(FetchDescriptor<NutritionTargets>(sortBy: [SortDescriptor(\.effectiveFrom)])).map { targets in
            BackupDocument.Targets(
                effectiveFrom: targets.effectiveFrom,
                kcal: targets.kcal,
                proteinG: targets.proteinG,
                fatG: targets.fatG,
                isManual: targets.isManual,
                bodyWeightKg: targets.bodyWeightKg,
                goalWeightKg: targets.goalWeightKg,
                heightCm: targets.heightCm,
                age: targets.age,
                sex: targets.sexRaw,
                activityLevel: targets.activityLevelRaw,
                deficitKcal: targets.deficitKcal,
                proteinPerKg: targets.proteinPerKg,
                fatPercentOfCalories: targets.fatPercentOfCalories
            )
        }
        return document
    }

    /// Position in the list → file id.
    private static func ids<Model: PersistentModel>(_ models: [Model]) -> [PersistentIdentifier: Int] {
        Dictionary(uniqueKeysWithValues: models.enumerated().map { ($1.persistentModelID, $0) })
    }
}

/// Inserts a validated backup's records and reconnects them. The caller
/// deletes what was there and saves.
@MainActor
private struct BackupImporter {
    let context: ModelContext

    func insert(_ document: BackupDocument, updating settings: UserSettings) {
        settings.apply(document.settings)

        var exercises: [Int: Exercise] = [:]
        for item in document.exercises {
            let exercise = Exercise(name: item.name, primaryMuscle: .fullBody, equipment: .other, category: .isolation, createdAt: item.createdAt)
            exercise.primaryMuscleRaw = item.primaryMuscle
            exercise.equipmentRaw = item.equipment
            exercise.categoryRaw = item.category
            exercise.isArchived = item.isArchived
            context.insert(exercise)
            exercises[item.id] = exercise
        }

        var partners: [Int: Partner] = [:]
        for item in document.partners {
            let partner = Partner(name: item.name, keepsHistory: item.keepsHistory, createdAt: item.createdAt)
            context.insert(partner)
            partners[item.id] = partner
        }

        var days: [Int: ProgramDay] = [:]
        var slots: [Int: PlannedExercise] = [:]
        for item in document.programs {
            let program = Program(name: item.name, notes: item.notes, isActive: item.isActive, createdAt: item.createdAt)
            program.nextDayIndex = item.nextDayIndex
            context.insert(program)
            for (order, dayItem) in item.days.enumerated() {
                let day = ProgramDay(name: dayItem.name, order: order, muscleGroups: [])
                day.muscleGroupsRaw = dayItem.muscleGroups
                context.insert(day)
                day.program = program
                days[dayItem.id] = day
                for (order, slotItem) in dayItem.slots.enumerated() {
                    let slot = PlannedExercise(
                        order: order,
                        targetSets: slotItem.targetSets,
                        repRange: slotItem.repRange,
                        restRange: slotItem.restRange,
                        loadIncrementKg: slotItem.loadIncrementKg
                    )
                    context.insert(slot)
                    slot.day = day
                    slot.exercise = slotItem.exerciseID.flatMap { exercises[$0] }
                    slots[slotItem.id] = slot
                }
            }
        }

        for item in document.workouts {
            let session = WorkoutSession(date: item.date, programName: item.programName, programDayName: item.programDayName, isDuo: item.isDuo)
            session.startedAt = item.startedAt
            session.endedAt = item.endedAt
            session.notes = item.notes
            context.insert(session)
            session.programDay = item.programDayID.flatMap { days[$0] }
            session.partner = item.partnerID.flatMap { partners[$0] }
            for (order, exerciseItem) in item.exercises.enumerated() {
                let sessionExercise = SessionExercise(
                    order: order,
                    repRange: exerciseItem.repRange,
                    restRange: exerciseItem.restRange,
                    loadIncrementKg: exerciseItem.loadIncrementKg,
                    isSessionSwap: exerciseItem.isSessionSwap
                )
                context.insert(sessionExercise)
                sessionExercise.session = session
                sessionExercise.exercise = exerciseItem.exerciseID.flatMap { exercises[$0] }
                sessionExercise.plannedExercise = exerciseItem.slotID.flatMap { slots[$0] }
                for setItem in exerciseItem.sets {
                    let set = LoggedSet(
                        setIndex: setItem.index,
                        weightKg: setItem.weightKg,
                        targetReps: setItem.targetReps,
                        isWarmup: setItem.isWarmup
                    )
                    set.performedByRaw = setItem.performedBy
                    set.achievedReps = setItem.achievedReps
                    set.rir = setItem.rir
                    set.setDuration = setItem.setDuration
                    set.restBefore = setItem.restBefore
                    set.restStatusRaw = setItem.restStatus
                    set.completedAt = setItem.completedAt
                    context.insert(set)
                    set.sessionExercise = sessionExercise
                    set.exercise = setItem.exerciseID.flatMap { exercises[$0] }
                    set.partner = setItem.partnerID.flatMap { partners[$0] }
                }
            }
        }

        for item in document.cardioSessions {
            let session = CardioSession(type: .other, startedAt: item.startedAt)
            session.typeRaw = item.type
            session.endedAt = item.endedAt
            session.distanceKm = item.distanceKm
            session.avgHeartRate = item.avgHeartRate
            session.rpe = item.rpe
            session.speedKmh = item.speedKmh
            session.inclinePercent = item.inclinePercent
            session.level = item.level
            session.estimatedKcal = item.estimatedKcal
            session.notes = item.notes
            context.insert(session)
            if let intervals = item.intervals {
                let plan = CardioIntervalPlan(workSeconds: intervals.workSeconds, restSeconds: intervals.restSeconds, rounds: intervals.rounds)
                context.insert(plan)
                session.intervalPlan = plan
            }
        }

        for item in document.bodyWeights {
            let entry = BodyWeightEntry(date: item.date, kg: item.kg)
            entry.sourceRaw = item.source
            context.insert(entry)
        }
        for item in document.attendance {
            let entry = AttendanceDay(day: item.day, status: .went, isManual: item.isManual)
            entry.statusRaw = item.status
            entry.kindRaw = item.kind
            context.insert(entry)
        }
        for item in document.steps {
            let entry = StepEntry(day: item.day, steps: item.steps, updatedAt: item.updatedAt)
            entry.sourceRaw = item.source
            context.insert(entry)
        }

        var foods: [Int: SavedFood] = [:]
        for item in document.savedFoods {
            let food = SavedFood(name: item.name, kcal: item.kcal, proteinG: item.proteinG, fatG: item.fatG, createdAt: item.createdAt)
            food.lastUsedAt = item.lastUsedAt
            food.useCount = item.useCount
            context.insert(food)
            foods[item.id] = food
        }
        for item in document.foodEntries {
            let entry = FoodEntry(loggedAt: item.loggedAt, name: item.name, kcal: item.kcal, proteinG: item.proteinG, fatG: item.fatG)
            context.insert(entry)
            entry.savedFood = item.savedFoodID.flatMap { foods[$0] }
        }
        for item in document.targets {
            let targets = NutritionTargets(
                effectiveFrom: item.effectiveFrom,
                kcal: item.kcal,
                proteinG: item.proteinG,
                fatG: item.fatG,
                isManual: item.isManual
            )
            targets.bodyWeightKg = item.bodyWeightKg
            targets.goalWeightKg = item.goalWeightKg
            targets.heightCm = item.heightCm
            targets.age = item.age
            targets.sexRaw = item.sex
            targets.activityLevelRaw = item.activityLevel
            targets.deficitKcal = item.deficitKcal
            targets.proteinPerKg = item.proteinPerKg
            targets.fatPercentOfCalories = item.fatPercentOfCalories
            context.insert(targets)
        }
    }
}

extension UserSettings {
    /// Every preference. The seed version and whether iOS was asked for
    /// notifications belong to this install, not to the user's data.
    var backup: BackupDocument.Settings {
        let defaults = trainingDefaults
        return BackupDocument.Settings(
            createdAt: createdAt,
            appearance: appearanceRaw,
            weightUnit: weightUnitRaw,
            weightStepKg: weightStepKg,
            upperBodyIncrementKg: upperBodyIncrementKg,
            lowerBodyCompoundIncrementKg: lowerBodyCompoundIncrementKg,
            heavyCompoundRest: defaults.heavyCompoundRest,
            accessoryCompoundRest: defaults.accessoryCompoundRest,
            isolationRest: defaults.isolationRest,
            weeklyGymTarget: weeklyGymTarget,
            plannedWeekdays: plannedWeekdays,
            weeklyCardioTargetMinutes: weeklyCardioTargetMinutes,
            dailyStepGoal: dailyStepGoal,
            birthYear: birthYear,
            sex: sexRaw,
            heightCm: heightCm,
            maxHeartRateOverride: maxHeartRateOverride,
            cardioKcalAddBack: cardioKcalAddBackRaw,
            restNotificationsEnabled: restNotificationsEnabled,
            gymReminderEnabled: gymReminderEnabled,
            gymReminderMinuteOfDay: gymReminderMinuteOfDay,
            proteinReminderEnabled: proteinReminderEnabled,
            proteinReminderMinuteOfDay: proteinReminderMinuteOfDay
        )
    }

    fileprivate func apply(_ backup: BackupDocument.Settings) {
        createdAt = backup.createdAt
        appearanceRaw = backup.appearance
        weightUnitRaw = backup.weightUnit
        weightStepKg = backup.weightStepKg
        upperBodyIncrementKg = backup.upperBodyIncrementKg
        lowerBodyCompoundIncrementKg = backup.lowerBodyCompoundIncrementKg
        heavyCompoundRestMin = backup.heavyCompoundRest.min
        heavyCompoundRestTarget = backup.heavyCompoundRest.target
        heavyCompoundRestMax = backup.heavyCompoundRest.max
        accessoryCompoundRestMin = backup.accessoryCompoundRest.min
        accessoryCompoundRestTarget = backup.accessoryCompoundRest.target
        accessoryCompoundRestMax = backup.accessoryCompoundRest.max
        isolationRestMin = backup.isolationRest.min
        isolationRestTarget = backup.isolationRest.target
        isolationRestMax = backup.isolationRest.max
        weeklyGymTarget = backup.weeklyGymTarget
        plannedWeekdays = backup.plannedWeekdays
        weeklyCardioTargetMinutes = backup.weeklyCardioTargetMinutes
        dailyStepGoal = backup.dailyStepGoal
        birthYear = backup.birthYear
        sexRaw = backup.sex
        heightCm = backup.heightCm
        maxHeartRateOverride = backup.maxHeartRateOverride
        cardioKcalAddBackRaw = backup.cardioKcalAddBack
        restNotificationsEnabled = backup.restNotificationsEnabled
        gymReminderEnabled = backup.gymReminderEnabled
        gymReminderMinuteOfDay = backup.gymReminderMinuteOfDay
        proteinReminderEnabled = backup.proteinReminderEnabled
        proteinReminderMinuteOfDay = backup.proteinReminderMinuteOfDay
    }
}

/// "1.0.0 (1)"
enum AppVersion {
    static var current: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}
