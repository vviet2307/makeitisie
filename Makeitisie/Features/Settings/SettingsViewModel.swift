import Foundation
import MakeitisieCore

/// Edits `UserSettings`. Every change is persisted immediately.
///
/// Weights are stored in kg; the increment properties here are expressed in
/// the user's display unit and snapped to the unit's common plate options.
@MainActor
@Observable
final class SettingsViewModel {
    static let weeklyGymTargetRange = 1...7

    private(set) var settings: UserSettings?
    var errorAlert = ErrorAlert()

    private let repository: SettingsRepository

    init(repository: SettingsRepository) {
        self.repository = repository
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
