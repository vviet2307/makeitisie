import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Performed set text")
struct PerformedSetFormatterTests {
    private let english = Locale(identifier: "en_US")

    @Test("Single sets")
    func single() {
        #expect(PerformedSetFormatter.string(for: PerformedSet(weightKg: 62.5, reps: 8), unit: .kg, locale: english) == "62.5 kg × 8")
        #expect(PerformedSetFormatter.string(for: PerformedSet(weightKg: 0, reps: 12), unit: .kg, locale: english) == "12 reps")
    }

    @Test("Same weight collapses to one weight with a rep list")
    func sameWeight() {
        let sets = [PerformedSet(weightKg: 60, reps: 10), PerformedSet(weightKg: 60, reps: 10), PerformedSet(weightKg: 60, reps: 9)]
        #expect(PerformedSetFormatter.summary(of: sets, unit: .kg, locale: english) == "60 kg × 10, 10, 9")
    }

    @Test("Different weights list every set")
    func mixedWeights() {
        let sets = [PerformedSet(weightKg: 60, reps: 10), PerformedSet(weightKg: 62.5, reps: 8)]
        #expect(PerformedSetFormatter.summary(of: sets, unit: .kg, locale: english) == "60 kg × 10 · 62.5 kg × 8")
    }

    @Test("Unloaded sets and empty lists")
    func unloaded() {
        let sets = [PerformedSet(weightKg: 0, reps: 12), PerformedSet(weightKg: 0, reps: 10)]
        #expect(PerformedSetFormatter.summary(of: sets, unit: .kg, locale: english) == "12, 10 reps")
        #expect(PerformedSetFormatter.summary(of: [], unit: .kg, locale: english) == "")
    }

    @Test("Pounds")
    func pounds() {
        let set = PerformedSet(weightKg: WeightUnit.lb.toKilograms(135), reps: 5)
        #expect(PerformedSetFormatter.summary(of: [set, set], unit: .lb, locale: english) == "135 lb × 5, 5")
    }
}
