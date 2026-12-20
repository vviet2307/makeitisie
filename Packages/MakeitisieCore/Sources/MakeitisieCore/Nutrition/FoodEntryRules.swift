import Foundation

/// Why a food can't be logged.
public enum FoodEntryError: LocalizedError, Equatable, Sendable {
    case nothingToLog
    case kcalOutOfRange(ClosedRange<Int>)
    case gramsOutOfRange(ClosedRange<Double>)
    case nameTooLong(Int)

    public var message: String {
        switch self {
        case .nothingToLog:
            "Enter calories, protein or fat."
        case let .kcalOutOfRange(range):
            "Calories must be between \(range.lowerBound) and \(range.upperBound.formatted()) per entry."
        case let .gramsOutOfRange(range):
            "Protein and fat must be between \(Int(range.lowerBound)) and \(Int(range.upperBound)) g per entry."
        case let .nameTooLong(limit):
            "Names can be up to \(limit) characters."
        }
    }

    public var errorDescription: String? { message }
}

/// A food as typed in quick add, before it is logged.
public struct FoodDraft: Equatable, Sendable {
    /// May be empty: the name is optional.
    public var name: String
    public var macros: Macros

    public init(name: String, macros: Macros) {
        self.name = name
        self.macros = macros
    }

    /// The draft with its name tidied, or the reason it can't be logged.
    public func validated() throws(FoodEntryError) -> FoodDraft {
        let name = FoodEntryRules.normalizedName(name)
        guard name.count <= FoodEntryRules.nameLength else { throw .nameTooLong(FoodEntryRules.nameLength) }
        guard FoodEntryRules.kcalRange.contains(macros.kcal) else { throw .kcalOutOfRange(FoodEntryRules.kcalRange) }
        for grams in [macros.proteinG, macros.fatG] where !(grams.isFinite && FoodEntryRules.gramsRange.contains(grams)) {
            throw .gramsOutOfRange(FoodEntryRules.gramsRange)
        }
        guard macros.kcal > 0 || macros.proteinG > 0 || macros.fatG > 0 else { throw .nothingToLog }
        return FoodDraft(name: name, macros: macros)
    }

    /// Why the draft can't be logged, or `nil` when it can.
    public var validationError: FoodEntryError? {
        do throws(FoodEntryError) {
            _ = try validated()
            return nil
        } catch {
            return error
        }
    }
}

/// Limits and helpers for logging food.
public enum FoodEntryRules {
    public static let kcalRange = 0...5_000
    public static let gramsRange: ClosedRange<Double> = 0...500
    public static let nameLength = 60
    /// Shown for entries logged without a name.
    public static let unnamedTitle = "Quick add"

    /// Trimmed, with runs of whitespace collapsed to one space.
    public static func normalizedName(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Matches saved foods by name, ignoring case, accents and spacing.
    public static func nameKey(_ name: String) -> String {
        ExerciseNameKey.make(name)
    }

    public static func displayName(_ name: String) -> String {
        let normalized = normalizedName(name)
        return normalized.isEmpty ? unnamedTitle : normalized
    }

    /// Calories from protein (4 kcal/g) and fat (9 kcal/g) alone.
    public static func macroCalories(proteinG: Double, fatG: Double) -> Double {
        proteinG * 4 + fatG * 9
    }

    /// Protein and fat alone have clearly more calories than entered: likely
    /// a typo. A hint, never a block (labels round).
    public static func macrosExceedCalories(_ macros: Macros) -> Bool {
        macroCalories(proteinG: macros.proteinG, fatG: macros.fatG) > Double(macros.kcal) * 1.1 + 10
    }

    /// When an entry added to `day` is logged: now for today, midday for an
    /// earlier day.
    public static func loggedAt(on day: Date, now: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: day)
        if start == calendar.startOfDay(for: now) {
            return now
        }
        return calendar.date(byAdding: .hour, value: 12, to: start) ?? start
    }

    /// Parses what was typed into a number field: digits with at most one
    /// "." or "," as the decimal separator. Empty text is 0; anything else
    /// unreadable is `nil`.
    public static func number(from text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return 0 }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        guard normalized.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              normalized.filter({ $0 == "." }).count <= 1,
              let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    /// The numbers typed into quick add, or `nil` while a field isn't a
    /// number. Calories round to whole kcal; a value far past the limit
    /// stays out of range instead of overflowing.
    public static func macros(kcal: String, protein: String, fat: String) -> Macros? {
        guard let kcal = number(from: kcal), let protein = number(from: protein), let fat = number(from: fat) else {
            return nil
        }
        let pastLimit = kcalRange.upperBound + 1
        let wholeKcal = kcal < Double(pastLimit) ? Int(kcal.rounded()) : pastLimit
        return Macros(kcal: wholeKcal, proteinG: protein, fatG: fat)
    }
}

/// Ranks saved foods for the "recent" list.
public struct FoodUsage: Equatable, Sendable {
    public var name: String
    public var lastUsedAt: Date?
    public var useCount: Int

    public init(name: String, lastUsedAt: Date?, useCount: Int) {
        self.name = name
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
    }

    /// Most recently used first, then most used, then by name.
    public static func isRankedBefore(_ lhs: FoodUsage, _ rhs: FoodUsage) -> Bool {
        switch (lhs.lastUsedAt, rhs.lastUsedAt) {
        case let (left?, right?) where left != right:
            return left > right
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        default:
            if lhs.useCount != rhs.useCount {
                return lhs.useCount > rhs.useCount
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}
