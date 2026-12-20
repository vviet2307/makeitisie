import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Units and formatting")
struct FormattingTests {
    private let english = Locale(identifier: "en_US")

    @Test("Clock formatting", arguments: [
        (0, "0:00"),
        (5, "0:05"),
        (75, "1:15"),
        (600, "10:00"),
        (3_725, "1:02:05"),
        (-30, "0:00"),
    ])
    func clock(seconds: Int, expected: String) {
        #expect(DurationFormatting.clock(seconds) == expected)
    }

    @Test("Fractional intervals round down like a running timer")
    func clockInterval() {
        #expect(DurationFormatting.clock(89.99 as TimeInterval) == "1:29")
        #expect(DurationFormatting.clock(TimeInterval.infinity) == "0:00")
    }

    @Test("kg ↔ lb conversion round-trips")
    func conversion() {
        let kilograms = 62.5
        let pounds = WeightUnit.lb.fromKilograms(kilograms)
        #expect(abs(WeightUnit.lb.toKilograms(pounds) - kilograms) < 1e-9)
        #expect(WeightUnit.kg.fromKilograms(kilograms) == kilograms)
    }

    @Test("Weights display with at most two decimals")
    func weightStrings() {
        #expect(WeightFormatter.string(fromKilograms: 62.5, unit: .kg, locale: english) == "62.5 kg")
        #expect(WeightFormatter.string(fromKilograms: 60, unit: .kg, locale: english) == "60 kg")
        #expect(WeightFormatter.string(fromKilograms: 1.25, unit: .kg, includeUnit: false, locale: english) == "1.25")
        let fivePounds = WeightUnit.lb.toKilograms(5)
        #expect(WeightFormatter.string(fromKilograms: fivePounds, unit: .lb, locale: english) == "5 lb")
        #expect(WeightFormatter.string(fromKilograms: 1_000, unit: .kg, locale: english) == "1000 kg")
    }

    @Test("Increment pickers snap to the closest option after conversion")
    func closestOption() {
        #expect(WeightUnit.lb.closestIncrementOption(toKilograms: WeightUnit.lb.toKilograms(5)) == 5)
        #expect(WeightUnit.kg.closestIncrementOption(toKilograms: 2.4) == 2.5)
    }
}
