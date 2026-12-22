import Foundation
import MakeitisieCore
import Observation

/// Edits `UserSettings`. Every change is persisted immediately.
///
/// Weights are stored in kg; the increment properties here are expressed in
/// the user's display unit and snapped to the unit's common plate options.
@MainActor
@Observable
final class SettingsViewModel {
    static let weeklyGymTargetRange = 1...7
    static let weeklyCardioTargetRange = 10...600
    static let weeklyCardioTargetStep = 10

    private(set) var settings: UserSettings?
    /// iOS notification permission; `nil` until loaded.
    private(set) var notificationPermission: NotificationPermission?
    var errorAlert = ErrorAlert()

    private let repository: SettingsRepository
    private let restTimer: RestTimerCoordinator
    private let proteinReminder: ProteinReminderScheduler
    private let gymReminder: GymReminderScheduler

    init(
        repository: SettingsRepository,
        restTimer: RestTimerCoordinator,
        proteinReminder: ProteinReminderScheduler,
        gymReminder: GymReminderScheduler
    ) {
        self.repository = repository
        self.restTimer = restTimer
        self.proteinReminder = proteinReminder
        self.gymReminder = gymReminder
    }

    func load() {
        do {
            settings = try repository.current()
        } catch {
            errorAlert.show(error)
        }
    }

    var appearance: AppearancePreference {
        get { settings?.appearance ?? .dark }
        set { update { $0.appearance = newValue } }
    }

    /// Switching units also snaps the default increments to the new unit's
    /// plate options (2.5 kg → 5 lb), so what is shown is what is stored.
    var weightUnit: WeightUnit {
        get { settings?.weightUnit ?? .kg }
        set {
            update { settings in
                settings.weightUnit = newValue
                settings.weightStepKg = Self.snapped(settings.weightStepKg, to: newValue)
                settings.upperBodyIncrementKg = Self.snapped(settings.upperBodyIncrementKg, to: newValue)
                settings.lowerBodyCompoundIncrementKg = Self.snapped(settings.lowerBodyCompoundIncrementKg, to: newValue)
            }
            // The Lock Screen and the alert show the next set's weight.
            restTimer.refresh()
        }
    }

    var incrementOptions: [Double] { weightUnit.incrementOptions }

    /// Weight stepper step on set rows, in the display unit.
    var weightStep: Double {
        get { displayValue(ofKilograms: settings?.weightStepKg) }
        set {
            let kilograms = weightUnit.toKilograms(newValue)
            update { $0.weightStepKg = kilograms }
        }
    }

    var upperBodyIncrement: Double {
        get { displayValue(ofKilograms: settings?.upperBodyIncrementKg) }
        set {
            let kilograms = weightUnit.toKilograms(newValue)
            update { $0.upperBodyIncrementKg = kilograms }
        }
    }

    var lowerBodyCompoundIncrement: Double {
        get { displayValue(ofKilograms: settings?.lowerBodyCompoundIncrementKg) }
        set {
            let kilograms = weightUnit.toKilograms(newValue)
            update { $0.lowerBodyCompoundIncrementKg = kilograms }
        }
    }

    var weeklyGymTarget: Int {
        get { settings?.weeklyGymTarget ?? 4 }
        set {
            let clamped = min(max(newValue, Self.weeklyGymTargetRange.lowerBound), Self.weeklyGymTargetRange.upperBound)
            update { $0.weeklyGymTarget = clamped }
        }
    }

    /// First-run setup: as many gym days a week as there are planned days.
    func matchWeeklyTargetToPlannedDays() {
        guard !plannedWeekdays.isEmpty else { return }
        weeklyGymTarget = plannedWeekdays.count
    }

    /// The share of cardio calories added to the day's calorie target.
    var cardioKcalAddBack: CardioKcalAddBack {
        get { settings?.cardioKcalAddBack ?? .off }
        set { update { $0.cardioKcalAddBack = newValue } }
    }

    /// Minutes of cardio a week the Cardio screen measures against.
    var weeklyCardioTargetMinutes: Int {
        get { settings?.weeklyCardioTargetMinutes ?? 150 }
        set {
            let clamped = min(max(newValue, Self.weeklyCardioTargetRange.lowerBound), Self.weeklyCardioTargetRange.upperBound)
            update { $0.weeklyCardioTargetMinutes = clamped }
        }
    }

    /// Planned gym days, `Calendar` weekday numbers (1 = Sunday). A planned
    /// day without training or a rest mark shows as missed.
    var plannedWeekdays: Set<Int> {
        Set(settings?.plannedWeekdays ?? [])
    }

    func togglePlannedWeekday(_ weekday: Int) {
        guard (1...7).contains(weekday) else { return }
        var days = plannedWeekdays
        if days.contains(weekday) {
            days.remove(weekday)
        } else {
            days.insert(weekday)
        }
        update { $0.plannedWeekdays = days.sorted() }
        gymReminder.refresh()
    }

    /// "Gym day" on the planned days. Turning it on asks for permission if
    /// iOS has never asked.
    var gymReminderEnabled: Bool {
        get { settings?.gymReminderEnabled ?? false }
        set {
            update { $0.gymReminderEnabled = newValue }
            gymReminder.refresh()
            if newValue {
                Task { await requestReminderPermissionIfNeeded() }
            }
        }
    }

    var gymReminderTime: Date {
        get { Self.time(fromMinuteOfDay: settings?.gymReminderMinuteOfDay ?? GymReminder.defaultMinuteOfDay) }
        set {
            let minute = Self.minuteOfDay(from: newValue, fallback: GymReminder.defaultMinuteOfDay)
            update { $0.gymReminderMinuteOfDay = minute }
            gymReminder.refresh()
        }
    }

    var isGymReminderBlocked: Bool {
        gymReminderEnabled && notificationPermission == .denied
    }

    /// Notification when a rest reaches its target. Turning it on asks for
    /// permission if iOS has never asked.
    var restAlertsEnabled: Bool {
        get { settings?.restNotificationsEnabled ?? true }
        set {
            update { $0.restNotificationsEnabled = newValue }
            restTimer.refresh()
            if newValue {
                Task { await requestNotificationPermissionIfNeeded() }
            }
        }
    }

    /// Rest alerts are on, but iOS blocks the app's notifications.
    var isRestAlertBlocked: Bool {
        restAlertsEnabled && notificationPermission == .denied
    }

    /// "You still need X g protein today" in the evening. Turning it on asks
    /// for permission if iOS has never asked.
    var proteinReminderEnabled: Bool {
        get { settings?.proteinReminderEnabled ?? false }
        set {
            update { $0.proteinReminderEnabled = newValue }
            proteinReminder.refresh()
            if newValue {
                Task { await requestReminderPermissionIfNeeded() }
            }
        }
    }

    /// The reminder time as a date today, for a time picker.
    var proteinReminderTime: Date {
        get { Self.time(fromMinuteOfDay: settings?.proteinReminderMinuteOfDay ?? ProteinReminder.defaultMinuteOfDay) }
        set {
            let minute = Self.minuteOfDay(from: newValue, fallback: ProteinReminder.defaultMinuteOfDay)
            update { $0.proteinReminderMinuteOfDay = minute }
            proteinReminder.refresh()
        }
    }

    var isProteinReminderBlocked: Bool {
        proteinReminderEnabled && notificationPermission == .denied
    }

    func loadNotificationPermission() async {
        notificationPermission = await restTimer.notificationPermission()
    }

    /// "2.5 kg", "5 lb"
    func label(forIncrement value: Double) -> String {
        WeightFormatter.string(fromKilograms: weightUnit.toKilograms(value), unit: weightUnit)
    }

    private func displayValue(ofKilograms kilograms: Double?) -> Double {
        weightUnit.closestIncrementOption(toKilograms: kilograms ?? 2.5)
    }

    private static func snapped(_ kilograms: Double, to unit: WeightUnit) -> Double {
        unit.toKilograms(unit.closestIncrementOption(toKilograms: kilograms))
    }

    private func requestReminderPermissionIfNeeded() async {
        guard await proteinReminder.permission() == .notDetermined else {
            await loadNotificationPermission()
            return
        }
        notificationPermission = await proteinReminder.requestPermission()
        proteinReminder.refresh()
        gymReminder.refresh()
    }

    /// Wall-clock hour and minute, so a daylight-saving day shows the same time.
    private static func time(fromMinuteOfDay minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now)
            ?? Calendar.current.startOfDay(for: .now)
    }

    private static func minuteOfDay(from date: Date, fallback: Int) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? fallback / 60) * 60 + (parts.minute ?? fallback % 60)
    }

    private func requestNotificationPermissionIfNeeded() async {
        guard await restTimer.notificationPermission() == .notDetermined else {
            await loadNotificationPermission()
            return
        }
        notificationPermission = await restTimer.requestNotificationPermission()
        // Schedules the alert for a rest already running, now that it may show.
        restTimer.refresh()
    }

    private func update(_ change: (UserSettings) -> Void) {
        guard let settings else { return }
        change(settings)
        do {
            try repository.save()
        } catch {
            errorAlert.show(error)
        }
    }
}
