import Foundation

/// Which weight protein is set per kilogram of.
public enum ProteinBasis: String, CaseIterable, Codable, Sendable, Identifiable {
    case bodyWeight
    case goalWeight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bodyWeight: "Body weight"
        case .goalWeight: "Goal weight"
        }
    }
}

/// What the targets helper asks for.
public struct TargetInputs: Equatable, Sendable {
    public var bodyWeightKg: Double
    public var goalWeightKg: Double?
    public var heightCm: Double
    public var age: Int
    public var sex: BiologicalSex
    public var activityLevel: ActivityLevel
    /// Calories under maintenance per day.
    public var deficitKcal: Int
    public var proteinPerKg: Double
    public var proteinBasis: ProteinBasis
    /// 0.25 = 25 % of calories from fat.
    public var fatShare: Double

    public init(
        bodyWeightKg: Double,
        goalWeightKg: Double?,
        heightCm: Double,
        age: Int,
        sex: BiologicalSex,
        activityLevel: ActivityLevel,
        deficitKcal: Int = TargetCalculator.defaultDeficitKcal,
        proteinPerKg: Double = TargetCalculator.defaultProteinPerKg,
        proteinBasis: ProteinBasis = .bodyWeight,
        fatShare: Double = TargetCalculator.defaultFatShare
    ) {
        self.bodyWeightKg = bodyWeightKg
        self.goalWeightKg = goalWeightKg
        self.heightCm = heightCm
        self.age = age
        self.sex = sex
        self.activityLevel = activityLevel
        self.deficitKcal = deficitKcal
        self.proteinPerKg = proteinPerKg
        self.proteinBasis = proteinBasis
        self.fatShare = fatShare
    }

    /// The weight protein and the fat minimum are set per kilogram of.
    public var basisWeightKg: Double {
        guard proteinBasis == .goalWeight, let goalWeightKg else { return bodyWeightKg }
        return goalWeightKg
    }
}

/// Suggested targets with how they were reached and what to watch.
public struct TargetSuggestion: Equatable, Sendable {
    public enum Warning: Equatable, Sendable {
        /// Under the usual floor for the sex without supervision.
        case belowMinimum(kcal: Int)
        /// The fat share gave less than 0.6 g/kg, so fat was raised.
        case fatRaisedToMinimum(grams: Int)
        /// Protein and fat alone exceed the calories.
        case macrosExceedCalories

        public var message: String {
            switch self {
            case let .belowMinimum(kcal):
                "This is under \(kcal.formatted()) kcal a day. Eating this little is hard to sustain and best done with a professional. Consider a smaller deficit."
            case let .fatRaisedToMinimum(grams):
                "Fat was raised to \(grams) g, the minimum of about 0.6 g per kg, to support hormones."
            case .macrosExceedCalories:
                "Protein and fat alone are more than these calories. Lower protein or fat, or the deficit."
            }
        }
    }

    /// Mifflin-St Jeor.
    public var bmr: Int
    /// BMR × activity factor.
    public var maintenanceKcal: Int
    public var targets: MacroTargets
    public var warnings: [Warning]
}

/// Suggests daily targets for losing fat while keeping strength:
/// Mifflin-St Jeor BMR × activity factor minus a deficit, protein per kg and
/// fat as a share of calories with a floor.
public enum TargetCalculator {
    public static let defaultDeficitKcal = 500
    public static let deficitRange = 250...1_000
    public static let deficitStep = 50

    /// In a deficit, 1.6–2.4 g/kg keeps muscle; 2.0 is the default.
    public static let defaultProteinPerKg = 2.0
    public static let proteinPerKgRange: ClosedRange<Double> = 1.6...2.4
    public static let proteinPerKgStep = 0.1

    public static let defaultFatShare = 0.25
    public static let fatShareRange: ClosedRange<Double> = 0.20...0.35
    public static let fatShareStep = 0.01
    public static let minimumFatPerKg = 0.6

    /// From this BMI on, protein is better set per kg of goal weight.
    public static let goalWeightBMI = 30.0

    public static let weightRange: ClosedRange<Double> = 20...400
    public static let heightRange: ClosedRange<Double> = 100...250
    public static let ageRange = 13...100

    /// The calorie floor below which a warning shows.
    public static func minimumKcal(for sex: BiologicalSex) -> Int {
        switch sex {
        case .male: 1_500
        case .female: 1_200
        }
    }

    /// Mifflin-St Jeor: 10 × kg + 6.25 × cm − 5 × age, +5 for men, −161 for
    /// women.
    public static func bmr(weightKg: Double, heightCm: Double, age: Int, sex: BiologicalSex) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        switch sex {
        case .male: return base + 5
        case .female: return base - 161
        }
    }

    /// BMR × activity factor, rounded to 10 kcal.
    public static func maintenanceKcal(
        weightKg: Double,
        heightCm: Double,
        age: Int,
        sex: BiologicalSex,
        activityLevel: ActivityLevel
    ) -> Int {
        roundedToTen(bmr(weightKg: weightKg, heightCm: heightCm, age: age, sex: sex) * activityLevel.multiplier)
    }

    public static func bmi(weightKg: Double, heightCm: Double) -> Double {
        let meters = heightCm / 100
        guard meters > 0 else { return 0 }
        return weightKg / (meters * meters)
    }

    /// Goal weight once BMI reaches 30 and a goal weight is set.
    public static func suggestedProteinBasis(weightKg: Double, heightCm: Double, goalWeightKg: Double?) -> ProteinBasis {
        guard goalWeightKg != nil, bmi(weightKg: weightKg, heightCm: heightCm) >= goalWeightBMI else { return .bodyWeight }
        return .goalWeight
    }

    /// `nil` when an input is outside its range.
    public static func suggest(_ inputs: TargetInputs) -> TargetSuggestion? {
        guard isValid(inputs) else { return nil }

        let bmr = bmr(weightKg: inputs.bodyWeightKg, heightCm: inputs.heightCm, age: inputs.age, sex: inputs.sex)
        let maintenance = bmr * inputs.activityLevel.multiplier
        let kcal = roundedToTen(maintenance - Double(inputs.deficitKcal))

        let basis = inputs.basisWeightKg
        let protein = Int((basis * inputs.proteinPerKg).rounded())
        let fatFromShare = Double(kcal) * inputs.fatShare / 9
        let fatFloor = basis * minimumFatPerKg
        let fat = Int(Swift.max(fatFromShare, fatFloor).rounded())

        var warnings: [TargetSuggestion.Warning] = []
        let floor = minimumKcal(for: inputs.sex)
        if kcal < floor {
            warnings.append(.belowMinimum(kcal: floor))
        }
        if fatFloor > fatFromShare {
            warnings.append(.fatRaisedToMinimum(grams: fat))
        }
        if macroCalories(proteinG: protein, fatG: fat) > kcal {
            warnings.append(.macrosExceedCalories)
        }

        return TargetSuggestion(
            bmr: Int(bmr.rounded()),
            maintenanceKcal: roundedToTen(maintenance),
            targets: MacroTargets(kcal: Swift.max(kcal, 0), proteinG: protein, fatG: fat),
            warnings: warnings
        )
    }

    public static func isValid(_ inputs: TargetInputs) -> Bool {
        let body = weightRange.contains(inputs.bodyWeightKg) && heightRange.contains(inputs.heightCm)
        let goal = inputs.goalWeightKg.map { weightRange.contains($0) } ?? true
        let person = ageRange.contains(inputs.age) && deficitRange.contains(inputs.deficitKcal)
        let shares = proteinPerKgRange.contains(inputs.proteinPerKg) && fatShareRange.contains(inputs.fatShare)
        return body && goal && person && shares
    }

    private static func roundedToTen(_ value: Double) -> Int {
        Int((value / 10).rounded()) * 10
    }

    private static func macroCalories(proteinG: Int, fatG: Int) -> Int {
        proteinG * 4 + fatG * 9
    }
}
