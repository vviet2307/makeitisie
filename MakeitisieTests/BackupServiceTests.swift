import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// Backup and restore between two in-memory stores: what one iPhone writes,
/// another must read back unchanged.
@MainActor
@Suite("Backup and restore")
struct BackupServiceTests {
    /// One iPhone: its own store and its own defaults.
    @MainActor
    private struct Phone {
        let container: ModelContainer
        let services: AppServices

        init() throws {
            container = try PersistenceController.makeContainer(inMemory: true)
            let defaults = try #require(UserDefaults(suiteName: "BackupServiceTests.\(UUID().uuidString)"))
            services = AppServices(context: container.mainContext, defaults: defaults)
            try services.seedIfNeeded()
        }

        /// The backup's contents without the moment it was made.
        func document() throws -> BackupDocument {
            var document = try BackupCodec.decode(try services.backup.makeBackup(now: .distantPast, appVersion: "test"))
            document.createdAt = .distantPast
            return document
        }

        func count<Model: PersistentModel>(_ type: Model.Type) throws -> Int {
            try container.mainContext.fetchCount(FetchDescriptor<Model>())
        }
    }

    private let t0 = Date(timeIntervalSinceReferenceDate: 790_000_000)

    /// A phone with some of everything on it.
    private func usedPhone() throws -> Phone {
        let phone = try Phone()
        let services = phone.services

        let settings = try services.settings.current()
        settings.weightUnit = .lb
        settings.gymReminderEnabled = true
        settings.plannedWeekdays = [2, 4, 6]
        settings.birthYear = 1990
        try services.settings.save()

        let day = try #require(try services.programs.activeProgram()?.nextDay)
        let session = try services.workouts.start(day: day, now: t0)
        let partner = try services.partners.create(name: "Alex", keepsHistory: true)
        try services.workouts.enableDuo(with: partner, in: session)
        for (index, set) in try #require(session.orderedExercises.first).orderedSets.prefix(4).enumerated() {
            try services.workouts.log(set, weightKg: 60, reps: 8, rir: 2, now: t0.addingTimeInterval(Double(index + 1) * 150))
        }
        try services.workouts.finish(session, now: t0.addingTimeInterval(1_800))
        try services.history.updateNotes("Good one", of: session.persistentModelID)

        try services.cardio.logPast(
            .run,
            startedAt: t0.addingTimeInterval(-86_400),
            details: CardioDetails(durationSeconds: 1_800, distanceKm: 5),
            now: t0
        )
        try services.bodyWeight.log(kilograms: 82.4, on: t0)
        try services.nutrition.saveManualTargets(MacroTargets(kcal: 2_200, proteinG: 160, fatG: 70), now: t0)
        try services.nutrition.log(
            FoodDraft(name: "Skyr", macros: Macros(kcal: 180, proteinG: 30, fatG: 1)),
            on: t0,
            saveAsFood: true,
            now: t0
        )
        return phone
    }

    @Test("A restored backup backs up to the same contents")
    func roundTrip() throws {
        let old = try usedPhone()
        let new = try Phone()
        let document = try old.document()
        #expect(document.workouts.count == 1)
        #expect(document.cardioSessions.count == 1)
        #expect(document.savedFoods.count == 1)
        #expect(document.partners.count == 1)

        try new.services.backup.restore(document)

        #expect(try new.document() == document)
        let workout = try #require(try new.services.history.workouts().first)
        #expect(workout.notes == "Good one")
        #expect(workout.partnerName == "Alex")
        #expect(try new.services.settings.current().weightUnit == .lb)
        #expect(try new.services.programs.activeProgram()?.nextDay?.name == "Lower A")
    }

    @Test("Restoring replaces what was there and keeps the observed settings object")
    func replaces() throws {
        let phone = try usedPhone()
        let empty = try Phone().document()
        let settings = try phone.services.settings.current()

        try phone.services.backup.restore(empty)

        #expect(try phone.services.settings.current() === settings)
        #expect(settings.weightUnit == .kg)
        #expect(try phone.count(UserSettings.self) == 1)
        #expect(try phone.count(WorkoutSession.self) == 0)
        #expect(try phone.count(LoggedSet.self) == 0)
        #expect(try phone.count(CardioSession.self) == 0)
        #expect(try phone.count(FoodEntry.self) == 0)
        #expect(try phone.count(AttendanceDay.self) == 0)
        #expect(try phone.document() == empty)
    }

    @Test("The app keeps working on restored data: the pre-fill and the next workout")
    func usableAfterRestore() throws {
        let new = try Phone()
        try new.services.backup.restore(try usedPhone().document())
        try new.services.seedIfNeeded()
        #expect(try new.count(Program.self) == 2)

        let program = try #require(try new.services.programs.activeProgram())
        let upperA = try #require(program.orderedDays.first)
        let session = try new.services.workouts.start(day: upperA, now: t0.addingTimeInterval(3 * 86_400))
        #expect(session.orderedExercises.first?.orderedSets.first?.weightKg == 60)
    }

    @Test("Nothing is replaced during a workout")
    func refusedDuringWorkout() throws {
        let phone = try usedPhone()
        let empty = try Phone().document()
        let day = try #require(try phone.services.programs.activeProgram()?.nextDay)
        let session = try phone.services.workouts.start(day: day, now: t0.addingTimeInterval(86_400))

        #expect(throws: RestoreError.sessionInProgress) { try phone.services.backup.restore(empty) }
        #expect(try phone.services.history.workouts().count == 1)
        #expect(try phone.services.workouts.activeSession() === session)
    }

    @Test("A running workout stays out of the backup")
    func activeWorkoutIsLeftOut() throws {
        let phone = try usedPhone()
        let day = try #require(try phone.services.programs.activeProgram()?.nextDay)
        try phone.services.workouts.start(day: day, now: t0.addingTimeInterval(86_400))
        #expect(try phone.document().workouts.count == 1)
    }

    @Test("The coordinator reports the result and ends the restoring state")
    func coordinator() async throws {
        let new = try Phone()
        let document = try usedPhone().document()
        #expect(new.services.welcome.isNeeded)

        await new.services.restore.restore(document)
        #expect(!new.services.restore.isRestoring)
        #expect(new.services.restore.outcome == .restored(document.contentsDescription))
        #expect(!new.services.welcome.isNeeded)

        let day = try #require(try new.services.programs.activeProgram()?.nextDay)
        try new.services.workouts.start(day: day, now: t0.addingTimeInterval(86_400))
        await new.services.restore.restore(document)
        guard case .failed = new.services.restore.outcome else {
            Issue.record("Expected the restore to fail during a workout")
            return
        }
    }

    @Test("The last backup date is remembered")
    func lastBackup() throws {
        let phone = try Phone()
        #expect(phone.services.backup.lastBackupAt == nil)
        phone.services.backup.recordBackup(at: t0)
        #expect(phone.services.backup.lastBackupAt == t0)
    }

    @Test("File names sort by date")
    func fileName() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7)))
        #expect(BackupViewModel.fileName(for: date, calendar: calendar) == "Makeitisie 2026-03-07")
    }
}
