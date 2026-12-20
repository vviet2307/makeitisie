import Foundation

/// Calories, protein and fat: what a food has or a day adds up to.
public struct Macros: Equatable, Sendable {
    public var kcal: Int
    public var proteinG: Double
    public var fatG: Double

    public init(kcal: Int, proteinG: Double, fatG: Double) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
    }

    public static let zero = Macros(kcal: 0, proteinG: 0, fatG: 0)

    public static func + (lhs: Macros, rhs: Macros) -> Macros {
        Macros(kcal: lhs.kcal + rhs.kcal, proteinG: lhs.proteinG + rhs.proteinG, fatG: lhs.fatG + rhs.fatG)
    }

    /// "320 kcal · 30 g P · 12 g F"
    public func summary(locale: Locale = .current) -> String {
        let kcal = kcal.formatted(.number.locale(locale))
        return "\(kcal) kcal · \(Self.grams(proteinG, locale: locale)) g P · \(Self.grams(fatG, locale: locale)) g F"
    }

    /// Whole grams, or one decimal under 10 g ("2.5").
    public static func grams(_ value: Double, locale: Locale = .current) -> String {
        let digits = abs(value) < 10 ? 0...1 : 0...0
        return value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }
}

/// Daily targets. Calories and fat are caps; protein is a minimum to reach.
public struct MacroTargets: Equatable, Sendable {
    public var kcal: Int
    public var proteinG: Int
    public var fatG: Int

    public init(kcal: Int, proteinG: Int, fatG: Int) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.fatG = fatG
    }

    /// Limits and steps for setting targets by hand with steppers.
    public static let kcalRange = 800...6_000
    public static let kcalStep = 50
    public static let proteinRange = 0...400
    public static let fatRange = 0...300
    public static let gramStep = 5

    /// The schema's defaults, used until targets are set.
    public static let starting = MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60)

    /// Clamped into the ranges above.
    public var clamped: MacroTargets {
        MacroTargets(
            kcal: Swift.min(Swift.max(kcal, Self.kcalRange.lowerBound), Self.kcalRange.upperBound),
            proteinG: Swift.min(Swift.max(proteinG, Self.proteinRange.lowerBound), Self.proteinRange.upperBound),
            fatG: Swift.min(Swift.max(fatG, Self.fatRange.lowerBound), Self.fatRange.upperBound)
        )
    }
}

/// One day's intake against its targets: "1,240 kcal left", "85 g protein to
/// go", "22 g fat left". Cardio calories are an estimate kept apart; only the
/// chosen share of them is added to the calorie target.
public struct MacroBudget: Equatable, Sendable {
    public var targets: MacroTargets
    public var eaten: Macros
    /// Estimated calories burned in cardio that day.
    public var cardioKcal: Int
    public var addBack: CardioKcalAddBack

    public init(targets: MacroTargets, eaten: Macros, cardioKcal: Int = 0, addBack: CardioKcalAddBack = .off) {
        self.targets = targets
        self.eaten = eaten
        self.cardioKcal = Swift.max(0, cardioKcal)
        self.addBack = addBack
    }

    /// The share of cardio calories added to the target.
    public var addedBackKcal: Int {
        addBack.addedKcal(of: cardioKcal)
    }

    /// The calorie target plus any cardio added back.
    public var kcalAllowance: Int { targets.kcal + addedBackKcal }

    /// Negative when over.
    public var kcalLeft: Int { kcalAllowance - eaten.kcal }
    public var isOverCalories: Bool { kcalLeft < 0 }

    /// Whole grams still needed; 0 once the goal is hit.
    public var proteinToGo: Int {
        Swift.max(0, Int((Double(targets.proteinG) - eaten.proteinG).rounded()))
    }
    public var isProteinGoalHit: Bool { proteinToGo == 0 }

    /// Whole grams; negative when over.
    public var fatLeft: Int { Int((Double(targets.fatG) - eaten.fatG).rounded()) }
    public var isOverFat: Bool { fatLeft < 0 }

    /// Share of each target used, 0…1, for the ring and bars.
    public var kcalProgress: Double { Self.progress(Double(eaten.kcal), of: Double(kcalAllowance)) }
    public var proteinProgress: Double { Self.progress(eaten.proteinG, of: Double(targets.proteinG)) }
    public var fatProgress: Double { Self.progress(eaten.fatG, of: Double(targets.fatG)) }

    /// "1,240 kcal left" or "120 kcal over".
    public func caloriesLine(locale: Locale = .current) -> String {
        let amount = abs(kcalLeft).formatted(.number.locale(locale))
        return isOverCalories ? "\(amount) kcal over" : "\(amount) kcal left"
    }

    /// "85 g protein to go" or "Protein goal hit".
    public func proteinLine(locale: Locale = .current) -> String {
        isProteinGoalHit ? "Protein goal hit" : "\(proteinToGo.formatted(.number.locale(locale))) g protein to go"
    }

    /// "22 g fat left" or "5 g fat over".
    public func fatLine(locale: Locale = .current) -> String {
        let amount = abs(fatLeft).formatted(.number.locale(locale))
        return isOverFat ? "\(amount) g fat over" : "\(amount) g fat left"
    }

    private static func progress(_ value: Double, of target: Double) -> Double {
        guard target > 0, value.isFinite else { return value > 0 ? 1 : 0 }
        return Swift.min(Swift.max(value / target, 0), 1)
    }
}
