import Foundation

/// Everything the app stores, as one file.
///
/// Records keep the raw strings the app stores for its enums, so a backup
/// never loses a value this version doesn't know. Records point at each
/// other with ids that only mean something inside the file. Unfinished
/// workouts and cardio sessions are left out.
///
/// When the stored data changes: add optional fields for additions, or raise
/// `currentVersion` and convert older files in `BackupCodec`.
public struct BackupDocument: Codable, Equatable, Sendable {
    public static let formatIdentifier = "makeitisie.backup"
    public static let currentVersion = 1

    public var format = Self.formatIdentifier
    public var version = Self.currentVersion
    public var createdAt: Date
    /// The app version that wrote the file, for support.
    public var appVersion: String

    public var settings: Settings
    public var exercises: [Exercise] = []
    public var programs: [Program] = []
    public var partners: [Partner] = []
    public var workouts: [Workout] = []
    public var cardioSessions: [CardioSession] = []
    public var bodyWeights: [BodyWeight] = []
    public var attendance: [Attendance] = []
    public var steps: [Steps] = []
    public var savedFoods: [SavedFood] = []
    public var foodEntries: [FoodEntry] = []
    public var targets: [Targets] = []

    public init(createdAt: Date, appVersion: String, settings: Settings) {
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.settings = settings
    }

    public struct Settings: Codable, Equatable, Sendable {
        public var createdAt: Date
        public var appearance: String
        public var weightUnit: String
        public var weightStepKg: Double
        public var upperBodyIncrementKg: Double
        public var lowerBodyCompoundIncrementKg: Double
        public var heavyCompoundRest: RestRange
        public var accessoryCompoundRest: RestRange
        public var isolationRest: RestRange
        public var weeklyGymTarget: Int
        public var plannedWeekdays: [Int]
        public var weeklyCardioTargetMinutes: Int
        public var dailyStepGoal: Int
        public var birthYear: Int?
        public var sex: String?
        public var heightCm: Double?
        public var maxHeartRateOverride: Int?
        public var cardioKcalAddBack: Double
        public var restNotificationsEnabled: Bool
        public var gymReminderEnabled: Bool
        public var gymReminderMinuteOfDay: Int
        public var proteinReminderEnabled: Bool
        public var proteinReminderMinuteOfDay: Int

        public init(
            createdAt: Date,
            appearance: String,
            weightUnit: String,
            weightStepKg: Double,
            upperBodyIncrementKg: Double,
            lowerBodyCompoundIncrementKg: Double,
            heavyCompoundRest: RestRange,
            accessoryCompoundRest: RestRange,
            isolationRest: RestRange,
            weeklyGymTarget: Int,
            plannedWeekdays: [Int],
            weeklyCardioTargetMinutes: Int,
            dailyStepGoal: Int,
            birthYear: Int?,
            sex: String?,
            heightCm: Double?,
            maxHeartRateOverride: Int?,
            cardioKcalAddBack: Double,
            restNotificationsEnabled: Bool,
            gymReminderEnabled: Bool,
            gymReminderMinuteOfDay: Int,
            proteinReminderEnabled: Bool,
            proteinReminderMinuteOfDay: Int
        ) {
            self.createdAt = createdAt
            self.appearance = appearance
            self.weightUnit = weightUnit
            self.weightStepKg = weightStepKg
            self.upperBodyIncrementKg = upperBodyIncrementKg
            self.lowerBodyCompoundIncrementKg = lowerBodyCompoundIncrementKg
            self.heavyCompoundRest = heavyCompoundRest
            self.accessoryCompoundRest = accessoryCompoundRest
            self.isolationRest = isolationRest
            self.weeklyGymTarget = weeklyGymTarget
            self.plannedWeekdays = plannedWeekdays
            self.weeklyCardioTargetMinutes = weeklyCardioTargetMinutes
            self.dailyStepGoal = dailyStepGoal
            self.birthYear = birthYear
            self.sex = sex
            self.heightCm = heightCm
            self.maxHeartRateOverride = maxHeartRateOverride
            self.cardioKcalAddBack = cardioKcalAddBack
            self.restNotificationsEnabled = restNotificationsEnabled
            self.gymReminderEnabled = gymReminderEnabled
            self.gymReminderMinuteOfDay = gymReminderMinuteOfDay
            self.proteinReminderEnabled = proteinReminderEnabled
            self.proteinReminderMinuteOfDay = proteinReminderMinuteOfDay
        }
    }

    public struct Exercise: Codable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var primaryMuscle: String
        public var equipment: String
        public var category: String
        public var isArchived: Bool
        public var createdAt: Date

        public init(id: Int, name: String, primaryMuscle: String, equipment: String, category: String, isArchived: Bool, createdAt: Date) {
            self.id = id
            self.name = name
            self.primaryMuscle = primaryMuscle
            self.equipment = equipment
            self.category = category
            self.isArchived = isArchived
            self.createdAt = createdAt
        }
    }

    public struct Program: Codable, Equatable, Sendable {
        public var name: String
        public var notes: String?
        public var isActive: Bool
        public var nextDayIndex: Int
        public var createdAt: Date
        public var days: [ProgramDay]

        public init(name: String, notes: String?, isActive: Bool, nextDayIndex: Int, createdAt: Date, days: [ProgramDay]) {
            self.name = name
            self.notes = notes
            self.isActive = isActive
            self.nextDayIndex = nextDayIndex
            self.createdAt = createdAt
            self.days = days
        }
    }

    /// Days and slots are listed in order.
    public struct ProgramDay: Codable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var muscleGroups: [String]
        public var slots: [Slot]

        public init(id: Int, name: String, muscleGroups: [String], slots: [Slot]) {
            self.id = id
            self.name = name
            self.muscleGroups = muscleGroups
            self.slots = slots
        }
    }

    /// A planned exercise.
    public struct Slot: Codable, Equatable, Sendable {
        public var id: Int
        public var exerciseID: Int?
        public var targetSets: Int
        public var repRange: RepRange
        public var restRange: RestRange
        public var loadIncrementKg: Double

        public init(id: Int, exerciseID: Int?, targetSets: Int, repRange: RepRange, restRange: RestRange, loadIncrementKg: Double) {
            self.id = id
            self.exerciseID = exerciseID
            self.targetSets = targetSets
            self.repRange = repRange
            self.restRange = restRange
            self.loadIncrementKg = loadIncrementKg
        }
    }

    public struct Partner: Codable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var keepsHistory: Bool
        public var createdAt: Date

        public init(id: Int, name: String, keepsHistory: Bool, createdAt: Date) {
            self.id = id
            self.name = name
            self.keepsHistory = keepsHistory
            self.createdAt = createdAt
        }
    }

    public struct Workout: Codable, Equatable, Sendable {
        public var date: Date
        public var startedAt: Date?
        public var endedAt: Date
        public var notes: String
        public var isDuo: Bool
        public var programName: String
        public var programDayName: String
        public var programDayID: Int?
        public var partnerID: Int?
        /// In workout order.
        public var exercises: [WorkoutExercise]

        public init(
            date: Date,
            startedAt: Date?,
            endedAt: Date,
            notes: String,
            isDuo: Bool,
            programName: String,
            programDayName: String,
            programDayID: Int?,
            partnerID: Int?,
            exercises: [WorkoutExercise]
        ) {
            self.date = date
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.notes = notes
            self.isDuo = isDuo
            self.programName = programName
            self.programDayName = programDayName
            self.programDayID = programDayID
            self.partnerID = partnerID
            self.exercises = exercises
        }
    }

    public struct WorkoutExercise: Codable, Equatable, Sendable {
        public var exerciseID: Int?
        public var slotID: Int?
        public var repRange: RepRange
        public var restRange: RestRange
        public var loadIncrementKg: Double
        public var isSessionSwap: Bool
        public var sets: [WorkoutSet]

        public init(
            exerciseID: Int?,
            slotID: Int?,
            repRange: RepRange,
            restRange: RestRange,
            loadIncrementKg: Double,
            isSessionSwap: Bool,
            sets: [WorkoutSet]
        ) {
            self.exerciseID = exerciseID
            self.slotID = slotID
            self.repRange = repRange
            self.restRange = restRange
            self.loadIncrementKg = loadIncrementKg
            self.isSessionSwap = isSessionSwap
            self.sets = sets
        }
    }

    public struct WorkoutSet: Codable, Equatable, Sendable {
        public var index: Int
        public var exerciseID: Int?
        public var partnerID: Int?
        public var performedBy: String
        public var isWarmup: Bool
        public var weightKg: Double
        public var targetReps: Int
        public var achievedReps: Int?
        public var rir: Int?
        public var setDuration: Double?
        public var restBefore: Double?
        public var restStatus: String?
        public var completedAt: Date?

        public init(
            index: Int,
            exerciseID: Int?,
            partnerID: Int?,
            performedBy: String,
            isWarmup: Bool,
            weightKg: Double,
            targetReps: Int,
            achievedReps: Int?,
            rir: Int?,
            setDuration: Double?,
            restBefore: Double?,
            restStatus: String?,
            completedAt: Date?
        ) {
            self.index = index
            self.exerciseID = exerciseID
            self.partnerID = partnerID
            self.performedBy = performedBy
            self.isWarmup = isWarmup
            self.weightKg = weightKg
            self.targetReps = targetReps
            self.achievedReps = achievedReps
            self.rir = rir
            self.setDuration = setDuration
            self.restBefore = restBefore
            self.restStatus = restStatus
            self.completedAt = completedAt
        }
    }

    public struct CardioSession: Codable, Equatable, Sendable {
        public struct Intervals: Codable, Equatable, Sendable {
            public var workSeconds: Int
            public var restSeconds: Int
            public var rounds: Int

            public init(workSeconds: Int, restSeconds: Int, rounds: Int) {
                self.workSeconds = workSeconds
                self.restSeconds = restSeconds
                self.rounds = rounds
            }
        }

        public var type: String
        public var startedAt: Date
        public var endedAt: Date
        public var distanceKm: Double?
        public var avgHeartRate: Int?
        public var rpe: Int?
        public var speedKmh: Double?
        public var inclinePercent: Double?
        public var level: Int?
        public var estimatedKcal: Double?
        public var notes: String
        public var intervals: Intervals?

        public init(
            type: String,
            startedAt: Date,
            endedAt: Date,
            distanceKm: Double?,
            avgHeartRate: Int?,
            rpe: Int?,
            speedKmh: Double?,
            inclinePercent: Double?,
            level: Int?,
            estimatedKcal: Double?,
            notes: String,
            intervals: Intervals?
        ) {
            self.type = type
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.distanceKm = distanceKm
            self.avgHeartRate = avgHeartRate
            self.rpe = rpe
            self.speedKmh = speedKmh
            self.inclinePercent = inclinePercent
            self.level = level
            self.estimatedKcal = estimatedKcal
            self.notes = notes
            self.intervals = intervals
        }
    }

    public struct BodyWeight: Codable, Equatable, Sendable {
        public var date: Date
        public var kg: Double
        public var source: String

        public init(date: Date, kg: Double, source: String) {
            self.date = date
            self.kg = kg
            self.source = source
        }
    }

    public struct Attendance: Codable, Equatable, Sendable {
        public var day: Date
        public var status: String
        public var kind: String?
        public var isManual: Bool

        public init(day: Date, status: String, kind: String?, isManual: Bool) {
            self.day = day
            self.status = status
            self.kind = kind
            self.isManual = isManual
        }
    }

    public struct Steps: Codable, Equatable, Sendable {
        public var day: Date
        public var steps: Int
        public var source: String
        public var updatedAt: Date

        public init(day: Date, steps: Int, source: String, updatedAt: Date) {
            self.day = day
            self.steps = steps
            self.source = source
            self.updatedAt = updatedAt
        }
    }

    public struct SavedFood: Codable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var kcal: Int
        public var proteinG: Double
        public var fatG: Double
        public var createdAt: Date
        public var lastUsedAt: Date?
        public var useCount: Int

        public init(id: Int, name: String, kcal: Int, proteinG: Double, fatG: Double, createdAt: Date, lastUsedAt: Date?, useCount: Int) {
            self.id = id
            self.name = name
            self.kcal = kcal
            self.proteinG = proteinG
            self.fatG = fatG
            self.createdAt = createdAt
            self.lastUsedAt = lastUsedAt
            self.useCount = useCount
        }
    }

    public struct FoodEntry: Codable, Equatable, Sendable {
        public var loggedAt: Date
        public var name: String
        public var kcal: Int
        public var proteinG: Double
        public var fatG: Double
        public var savedFoodID: Int?

        public init(loggedAt: Date, name: String, kcal: Int, proteinG: Double, fatG: Double, savedFoodID: Int?) {
            self.loggedAt = loggedAt
            self.name = name
            self.kcal = kcal
            self.proteinG = proteinG
            self.fatG = fatG
            self.savedFoodID = savedFoodID
        }
    }

    public struct Targets: Codable, Equatable, Sendable {
        public var effectiveFrom: Date
        public var kcal: Int
        public var proteinG: Int
        public var fatG: Int
        public var isManual: Bool
        public var bodyWeightKg: Double?
        public var goalWeightKg: Double?
        public var heightCm: Double?
        public var age: Int?
        public var sex: String?
        public var activityLevel: String?
        public var deficitKcal: Int?
        public var proteinPerKg: Double?
        public var fatPercentOfCalories: Double?

        public init(
            effectiveFrom: Date,
            kcal: Int,
            proteinG: Int,
            fatG: Int,
            isManual: Bool,
            bodyWeightKg: Double?,
            goalWeightKg: Double?,
            heightCm: Double?,
            age: Int?,
            sex: String?,
            activityLevel: String?,
            deficitKcal: Int?,
            proteinPerKg: Double?,
            fatPercentOfCalories: Double?
        ) {
            self.effectiveFrom = effectiveFrom
            self.kcal = kcal
            self.proteinG = proteinG
            self.fatG = fatG
            self.isManual = isManual
            self.bodyWeightKg = bodyWeightKg
            self.goalWeightKg = goalWeightKg
            self.heightCm = heightCm
            self.age = age
            self.sex = sex
            self.activityLevel = activityLevel
            self.deficitKcal = deficitKcal
            self.proteinPerKg = proteinPerKg
            self.fatPercentOfCalories = fatPercentOfCalories
        }
    }
}

extension BackupDocument {
    /// "42 workouts, 12 cardio sessions, 30 weigh-ins and 210 foods", for the
    /// restore confirmation.
    public var contentsDescription: String {
        let parts = [
            Self.count(workouts.count, "workout", "workouts"),
            Self.count(cardioSessions.count, "cardio session", "cardio sessions"),
            Self.count(programs.count, "program", "programs"),
            Self.count(bodyWeights.count, "weigh-in", "weigh-ins"),
            Self.count(foodEntries.count, "food entry", "food entries"),
        ].compactMap { $0 }
        guard let last = parts.last else { return "No workouts, food or weigh-ins yet" }
        return parts.count == 1 ? last : "\(parts.dropLast().joined(separator: ", ")) and \(last)"
    }

    private static func count(_ count: Int, _ one: String, _ many: String) -> String? {
        count == 0 ? nil : "\(count) \(count == 1 ? one : many)"
    }
}
