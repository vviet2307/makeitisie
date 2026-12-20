import Foundation
import SwiftData

/// Version 1 of the persisted schema.
///
/// The store is versioned from day one so later phases can evolve models with
/// explicit migration stages instead of risking a store that fails to open.
/// When a breaking change is needed: copy these model types into a
/// `SchemaV1` namespace, add `SchemaV2`, and append a `MigrationStage`.
enum SchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            Program.self,
            ProgramDay.self,
            PlannedExercise.self,
            Exercise.self,
            WorkoutSession.self,
            SessionExercise.self,
            LoggedSet.self,
            Partner.self,
            CardioSession.self,
            CardioIntervalPlan.self,
            StepEntry.self,
            BodyWeightEntry.self,
            AttendanceDay.self,
            FoodEntry.self,
            SavedFood.self,
            NutritionTargets.self,
            UserSettings.self,
        ]
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
