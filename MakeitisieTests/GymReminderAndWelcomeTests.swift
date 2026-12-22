import Foundation
import MakeitisieCore
import SwiftData
import Testing
@testable import Makeitisie

/// What the gym reminders are built from, and who sees the first-run setup.
@MainActor
@Suite("Gym reminders and welcome")
struct GymReminderAndWelcomeTests {
    private let container: ModelContainer
    private let services: AppServices
    private let defaults: UserDefaults
    private let calendar = Calendar.current
    private let t0 = Date(timeIntervalSinceReferenceDate: 790_000_000)

    init() throws {
        container = try PersistenceController.makeContainer(inMemory: true)
        defaults = try #require(UserDefaults(suiteName: "GymReminderAndWelcomeTests.\(UUID().uuidString)"))
        services = AppServices(context: container.mainContext, defaults: defaults, calendar: calendar)
        try services.seedIfNeeded()
    }

    private func morning() throws -> Date {
        try #require(calendar.date(byAdding: .hour, value: 8, to: calendar.startOfDay(for: t0)))
    }

    private func enableReminder() throws {
        let settings = try services.settings.current()
        settings.gymReminderEnabled = true
        settings.gymReminderMinuteOfDay = 18 * 60
        settings.plannedWeekdays = Array(1...7)
        try services.settings.save()
    }

    private func train(at date: Date) throws {
        let day = try #require(try services.programs.activeProgram()?.nextDay)
        let session = try services.workouts.start(day: day, now: date)
        let set = try #require(session.orderedExercises.first?.orderedSets.first)
        try services.workouts.log(set, weightKg: 60, reps: 8, rir: nil, now: date.addingTimeInterval(60))
        try services.workouts.finish(session, now: date.addingTimeInterval(1_800))
    }

    @Test("Off means no reminders; on, the first one names the next workout")
    func reminders() throws {
        let now = try morning()
        #expect(services.gymReminder.currentReminders(now: now).isEmpty)

        try enableReminder()
        let reminders = services.gymReminder.currentReminders(now: now)
        #expect(reminders.count == GymReminder.horizonDays)
        #expect(reminders.first?.body == "Upper A is up next.")
        #expect(reminders.first.map { calendar.isDate($0.fireDate, inSameDayAs: now) } == true)
        #expect(reminders.first.map { calendar.component(.hour, from: $0.fireDate) } == 18)
    }

    @Test("A day already trained gets no reminder")
    func trainedDay() throws {
        try enableReminder()
        let now = try morning()
        try train(at: now)

        let first = try #require(services.gymReminder.currentReminders(now: now.addingTimeInterval(3_600)).first)
        #expect(!calendar.isDate(first.fireDate, inSameDayAs: now))
        #expect(first.workoutName == "Lower A")
    }

    @Test("The setup is for someone new, once")
    func welcome() throws {
        #expect(services.welcome.isNeeded)
        services.welcome.complete()
        #expect(!services.welcome.isNeeded)
        let relaunched = AppServices(context: container.mainContext, defaults: defaults, calendar: calendar)
        #expect(!relaunched.welcome.isNeeded)
    }

    @Test("Anyone who already trained with the app never sees the setup")
    func welcomeAfterUpdate() throws {
        let day = try #require(try services.programs.activeProgram()?.nextDay)
        let session = try services.workouts.start(day: day, now: t0)
        #expect(!services.welcome.isNeeded)
        try services.workouts.discard(session)
        #expect(services.welcome.isNeeded)
        try train(at: t0)
        #expect(!services.welcome.isNeeded)
    }

    @Test("The setup's planned days become the weekly target")
    func weeklyTarget() throws {
        let viewModel = SettingsViewModel(
            repository: services.settings,
            restTimer: services.restTimer,
            proteinReminder: services.proteinReminder,
            gymReminder: services.gymReminder
        )
        viewModel.load()
        for weekday in 1...7 where viewModel.plannedWeekdays.contains(weekday) != [2, 4, 6].contains(weekday) {
            viewModel.togglePlannedWeekday(weekday)
        }
        viewModel.matchWeeklyTargetToPlannedDays()
        #expect(try services.settings.current().weeklyGymTarget == 3)
        #expect(Set(try services.settings.current().plannedWeekdays) == [2, 4, 6])
    }
}
