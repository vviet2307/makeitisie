import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Weight stepper")
struct WeightStepperTests {
    private let kg = WeightStepper(unit: .kg, step: 2.5)
    private let lb = WeightStepper(unit: .lb, step: 5)

    private func pounds(_ kilograms: Double) -> Double {
        WeightFormatter.value(fromKilograms: kilograms, unit: .lb)
    }

    @Test("Steps on the grid in kilograms")
    func onGrid() {
        #expect(kg.increment(kilograms: 60) == 62.5)
        #expect(kg.decrement(kilograms: 62.5) == 60)
        #expect(kg.increment(kilograms: 0) == 2.5)
    }

    @Test("Off-grid values snap to the next grid point in the stepping direction")
    func offGrid() {
        #expect(kg.increment(kilograms: 61) == 62.5)
        #expect(kg.decrement(kilograms: 61) == 60)
        #expect(kg.decrement(kilograms: 1) == 0)
    }

    @Test("Never goes below zero or above the maximum")
    func bounds() {
        #expect(kg.decrement(kilograms: 0) == 0)
        #expect(!kg.canDecrement(kilograms: 0))
        #expect(kg.increment(kilograms: WeightStepper.maximumKilograms) == WeightStepper.maximumKilograms)
        #expect(!kg.canIncrement(kilograms: WeightStepper.maximumKilograms))
        #expect(kg.decrement(kilograms: -5) == 0)
        #expect(kg.increment(kilograms: .nan) == 2.5)
    }

    @Test("Steps on the pound grid while storing kilograms")
    func poundGrid() {
        let start = WeightUnit.lb.toKilograms(135)
        let up = lb.increment(kilograms: start)
        #expect(pounds(up) == 140)
        #expect(pounds(lb.decrement(kilograms: up)) == 135)
        // 60 kg = 132.28 lb, off the 5 lb grid.
        #expect(pounds(lb.increment(kilograms: 60)) == 135)
        #expect(pounds(lb.decrement(kilograms: 60)) == 130)
    }

    @Test("Repeated stepping does not drift")
    func noDrift() {
        var value = 0.0
        for _ in 0..<100 { value = lb.increment(kilograms: value) }
        #expect(pounds(value) == 500)
        for _ in 0..<100 { value = lb.decrement(kilograms: value) }
        #expect(value == 0)
    }

    @Test("Invalid steps fall back to the smallest option; kg steps snap to the unit")
    func stepValidation() {
        #expect(WeightStepper(unit: .kg, step: 0).step == 0.5)
        #expect(WeightStepper(unit: .lb, step: -.infinity).step == 1)
        #expect(WeightStepper(unit: .lb, stepKilograms: 2.5).step == 5)
        #expect(WeightStepper(unit: .kg, stepKilograms: 1.25).step == 1.25)
    }
}
