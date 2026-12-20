import Foundation
import MakeitisieCore
import Observation

/// Daily targets, set by hand with steppers or suggested by the calculator
/// from weight, height, age, sex, activity and a deficit. New targets apply
/// from today; earlier days keep theirs.
@MainActor
@Observable
final class TargetsViewModel {
    enum Mode: String, CaseIterable, Identifiable {
        case calculator
        case manual

        var id: String { rawValue }

        var title: String {
            switch self {
            case .calculator: "Calculator"
            case .manual: "Manual"
            }
        }
    }

    enum ManualField: CaseIterable {
        case kcal
        case protein
        case fat
    }

    enum InputField {
        case bodyWeight
        case goalWeight
        case height
        case age
        case deficit
        case proteinPerKg
        case fatShare
    }

    /// Goal weight starts this far under body weight when first switched on.
    static let defaultGoalWeightFactor = 0.9

    private(set) var mode: Mode = .calculator
    private(set) var manualTargets = MacroTargets.starting
    private(set) var inputs: TargetInputs
    private(set) var hasTargets = false
    private(set) var unit: WeightUnit = .kg
    /// Bumped after each save, for a success haptic.
    private(set) var savedCount = 0
    var errorAlert = ErrorAlert()

    private var isLoaded = false
    private let nutrition: NutritionService
    private let settings: SettingsRepository

    init(nutrition: NutritionService, settings: SettingsRepository) {
        self.nutrition = nutrition
        self.settings = settings
        self.inputs = TargetInputs(
            bodyWeightKg: BodyWeightRules.defaultKilograms,
            goalWeightKg: nil,
            heightCm: NutritionService.defaultHeightCm,
            age: NutritionService.defaultAge,
            sex: .male,
            activityLevel: .lightlyActive
        )
    }

    /// Loads once, so coming back to the screen keeps unsaved edits.
    func loadIfNeeded(now: Date = .now) {
        guard !isLoaded else { return }
        do {
            let setup = try nutrition.targetsSetup(now: now)
            unit = try settings.current().weightUnit
            manualTargets = setup.targets
            inputs = setup.inputs
            hasTargets = setup.hasTargets
            mode = setup.hasTargets && setup.isManual ? .manual : .calculator
            isLoaded = true
        } catch {
            errorAlert.show(error)
        }
    }

    /// Bound to the mode picker.
    var selectedMode: Mode {
        get { mode }
        set { mode = newValue }
    }

    /// Saves the manual targets or the calculator's suggestion. Returns
    /// `false` and shows the error when it fails.
    func save(now: Date = .now) -> Bool {
        do {
            switch mode {
            case .manual:
                try nutrition.saveManualTargets(manualTargets, now: now)
            case .calculator:
                guard let suggestion else { throw NutritionError.invalidInputs }
                try nutrition.saveSuggestedTargets(suggestion, inputs: inputs, now: now)
            }
            hasTargets = true
            savedCount += 1
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    // MARK: - Manual

    func manualText(_ field: ManualField) -> String {
        manualValue(field, of: manualTargets).formatted()
    }

    func canStep(_ field: ManualField, by direction: Int) -> Bool {
        steppedManual(field, by: direction) != manualTargets
    }

    func step(_ field: ManualField, by direction: Int) {
        manualTargets = steppedManual(field, by: direction)
    }

    /// Protein and fat alone are more than the calories.
    var manualWarning: String? {
        let macroKcal = manualTargets.proteinG * 4 + manualTargets.fatG * 9
        guard macroKcal > manualTargets.kcal else { return nil }
        return "Protein and fat alone come to \(macroKcal.formatted()) kcal, more than the calorie target."
    }

    // MARK: - Calculator

    /// `nil` while an input is outside its range.
    var suggestion: TargetSuggestion? {
        TargetCalculator.suggest(inputs)
    }

    var sex: BiologicalSex {
        get { inputs.sex }
        set { inputs.sex = newValue }
    }

    var activityLevel: ActivityLevel {
        get { inputs.activityLevel }
        set { inputs.activityLevel = newValue }
    }

    var proteinBasis: ProteinBasis {
        get { inputs.proteinBasis }
        set { inputs.proteinBasis = newValue }
    }

    /// Switching on starts goal weight 10 % under body weight and picks the
    /// protein basis the calculator suggests for the BMI.
    var usesGoalWeight: Bool {
        get { inputs.goalWeightKg != nil }
        set {
            guard newValue else {
                inputs.goalWeightKg = nil
                inputs.proteinBasis = .bodyWeight
                return
            }
            let start = inputs.goalWeightKg
                ?? BodyWeightRules.step(inputs.bodyWeightKg * Self.defaultGoalWeightFactor, by: 0, unit: unit)
            inputs.goalWeightKg = Self.clamped(start, to: TargetCalculator.weightRange)
            inputs.proteinBasis = TargetCalculator.suggestedProteinBasis(
                weightKg: inputs.bodyWeightKg,
                heightCm: inputs.heightCm,
                goalWeightKg: inputs.goalWeightKg
            )
        }
    }

    /// Shown from BMI 30, where protein per kg of goal weight fits better.
    var bmiNote: String? {
        let bmi = TargetCalculator.bmi(weightKg: inputs.bodyWeightKg, heightCm: inputs.heightCm)
        guard bmi >= TargetCalculator.goalWeightBMI else { return nil }
        let value = bmi.formatted(.number.precision(.fractionLength(0)))
        return "BMI \(value): setting protein per kg of goal weight avoids an unrealistically high target."
    }

    func text(_ field: InputField) -> String {
        switch field {
        case .bodyWeight:
            BodyWeightFormat.number(inputs.bodyWeightKg, unit: unit)
        case .goalWeight:
            inputs.goalWeightKg.map { BodyWeightFormat.number($0, unit: unit) } ?? "–"
        case .height:
            inputs.heightCm.formatted(.number.precision(.fractionLength(0)))
        case .age:
            "\(inputs.age)"
        case .deficit:
            inputs.deficitKcal.formatted()
        case .proteinPerKg:
            inputs.proteinPerKg.formatted(.number.precision(.fractionLength(1)))
        case .fatShare:
            (inputs.fatShare * 100).formatted(.number.precision(.fractionLength(0)))
        }
    }

    func caption(_ field: InputField) -> String {
        switch field {
        case .bodyWeight, .goalWeight:
            unit.symbol
        case .height:
            unit == .lb ? "cm · \(Self.feetAndInches(inputs.heightCm))" : "cm"
        case .age:
            "years"
        case .deficit:
            "kcal under maintenance"
        case .proteinPerKg:
            "g per kg of \(inputs.proteinBasis == .goalWeight && usesGoalWeight ? "goal" : "body") weight"
        case .fatShare:
            "% of calories"
        }
    }

    func canStep(_ field: InputField, by direction: Int) -> Bool {
        steppedInputs(field, by: direction) != inputs
    }

    func step(_ field: InputField, by direction: Int) {
        inputs = steppedInputs(field, by: direction)
    }

    // MARK: - Stepping

    private func manualValue(_ field: ManualField, of targets: MacroTargets) -> Int {
        switch field {
        case .kcal: targets.kcal
        case .protein: targets.proteinG
        case .fat: targets.fatG
        }
    }

    private func steppedManual(_ field: ManualField, by direction: Int) -> MacroTargets {
        var next = manualTargets
        switch field {
        case .kcal:
            next.kcal = Self.snapped(next.kcal, step: MacroTargets.kcalStep, direction: direction, range: MacroTargets.kcalRange)
        case .protein:
            next.proteinG = Self.snapped(next.proteinG, step: MacroTargets.gramStep, direction: direction, range: MacroTargets.proteinRange)
        case .fat:
            next.fatG = Self.snapped(next.fatG, step: MacroTargets.gramStep, direction: direction, range: MacroTargets.fatRange)
        }
        return next
    }

    private func steppedInputs(_ field: InputField, by direction: Int) -> TargetInputs {
        var next = inputs
        let sign = Double(direction.signum())
        switch field {
        case .bodyWeight:
            next.bodyWeightKg = steppedWeight(inputs.bodyWeightKg, sign: sign)
        case .goalWeight:
            guard let goal = inputs.goalWeightKg else { return inputs }
            next.goalWeightKg = steppedWeight(goal, sign: sign)
        case .height:
            next.heightCm = Self.clamped(inputs.heightCm.rounded() + sign, to: TargetCalculator.heightRange)
        case .age:
            next.age = Self.clamped(inputs.age + direction.signum(), to: TargetCalculator.ageRange)
        case .deficit:
            next.deficitKcal = Self.snapped(
                inputs.deficitKcal,
                step: TargetCalculator.deficitStep,
                direction: direction,
                range: TargetCalculator.deficitRange
            )
        case .proteinPerKg:
            let value = ((inputs.proteinPerKg + sign * TargetCalculator.proteinPerKgStep) * 10).rounded() / 10
            next.proteinPerKg = Self.clamped(value, to: TargetCalculator.proteinPerKgRange)
        case .fatShare:
            let value = ((inputs.fatShare + sign * TargetCalculator.fatShareStep) * 100).rounded() / 100
            next.fatShare = Self.clamped(value, to: TargetCalculator.fatShareRange)
        }
        return next
    }

    /// ±1 kg (±2 lb), on the display unit's 0.1 grid.
    private func steppedWeight(_ kilograms: Double, sign: Double) -> Double {
        let stepped = BodyWeightRules.step(kilograms, by: sign * BodyWeightRules.coarseStep(for: unit), unit: unit)
        return Self.clamped(stepped, to: TargetCalculator.weightRange)
    }

    /// The next multiple of `step` in `direction`, so 2,030 steps to 2,050
    /// or 2,000; kept inside `range`.
    static func snapped(_ value: Int, step: Int, direction: Int, range: ClosedRange<Int>) -> Int {
        guard step > 0, direction != 0 else { return value }
        let floorMultiple = Int((Double(value) / Double(step)).rounded(.down)) * step
        let next: Int
        if direction > 0 {
            next = floorMultiple + step
        } else {
            next = floorMultiple == value ? value - step : floorMultiple
        }
        return clamped(next, to: range)
    }

    private static func clamped<Value: Comparable>(_ value: Value, to range: ClosedRange<Value>) -> Value {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// "5′ 11″"
    static func feetAndInches(_ centimeters: Double) -> String {
        let totalInches = Int((centimeters / 2.54).rounded())
        return "\(totalInches / 12)′ \(totalInches % 12)″"
    }
}
