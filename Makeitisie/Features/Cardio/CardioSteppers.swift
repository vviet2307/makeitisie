import MakeitisieCore
import SwiftUI

/// Speed, incline or level, whichever the type uses. Each can be left out
/// for a machine that doesn't show it.
struct MachineSettingsSteppers: View {
    let type: CardioType
    let unit: DistanceUnit
    @Binding var machine: CardioMachineSettings

    private var defaults: CardioMachineSettings { .defaults(for: type) }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            ForEach(type.settings, id: \.self) { setting in
                switch setting {
                case .speed: speedStepper
                case .incline: inclineStepper
                case .level: levelStepper
                }
            }
        }
    }

    private var speedStepper: some View {
        let speed = machine.speedKmh
        return OptionalValueStepper(
            title: "Speed",
            valueText: speed.map { CardioFormat.distanceNumber(km: $0, unit: unit) },
            caption: unit.speedSymbol,
            canDecrement: speed.map { CardioStepping.speed($0, by: -1, unit: unit) < $0 } ?? false,
            canIncrement: speed.map { CardioStepping.speed($0, by: 1, unit: unit) > $0 } ?? false,
            onAdd: { machine.speedKmh = defaults.speedKmh ?? CardioRules.defaultSpeedKmh },
            onRemove: { machine.speedKmh = nil },
            onDecrement: { machine.speedKmh = speed.map { CardioStepping.speed($0, by: -1, unit: unit) } },
            onIncrement: { machine.speedKmh = speed.map { CardioStepping.speed($0, by: 1, unit: unit) } }
        )
    }

    private var inclineStepper: some View {
        let incline = machine.inclinePercent
        return OptionalValueStepper(
            title: "Incline",
            valueText: incline.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) },
            caption: "%",
            canDecrement: incline.map { CardioStepping.incline($0, by: -1) < $0 } ?? false,
            canIncrement: incline.map { CardioStepping.incline($0, by: 1) > $0 } ?? false,
            onAdd: { machine.inclinePercent = defaults.inclinePercent ?? CardioRules.defaultInclinePercent },
            onRemove: { machine.inclinePercent = nil },
            onDecrement: { machine.inclinePercent = incline.map { CardioStepping.incline($0, by: -1) } },
            onIncrement: { machine.inclinePercent = incline.map { CardioStepping.incline($0, by: 1) } }
        )
    }

    private var levelStepper: some View {
        let level = machine.level
        return OptionalValueStepper(
            title: "Level",
            valueText: level.map { "\($0)" },
            canDecrement: level.map { CardioStepping.level($0, by: -1) < $0 } ?? false,
            canIncrement: level.map { CardioStepping.level($0, by: 1) > $0 } ?? false,
            onAdd: { machine.level = defaults.level ?? CardioRules.defaultLevel },
            onRemove: { machine.level = nil },
            onDecrement: { machine.level = level.map { CardioStepping.level($0, by: -1) } },
            onIncrement: { machine.level = level.map { CardioStepping.level($0, by: 1) } }
        )
    }
}

/// Work, rest and rounds for an interval session, with the total time.
struct IntervalPlanSteppers: View {
    @Binding var plan: IntervalPlan

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            ValueStepper(
                title: "Work",
                valueText: IntervalPlan.seconds(plan.workSeconds),
                canDecrement: step(\.workSeconds, by: -1, in: IntervalPlan.workRange) < plan.workSeconds,
                canIncrement: step(\.workSeconds, by: 1, in: IntervalPlan.workRange) > plan.workSeconds,
                onDecrement: { plan.workSeconds = step(\.workSeconds, by: -1, in: IntervalPlan.workRange) },
                onIncrement: { plan.workSeconds = step(\.workSeconds, by: 1, in: IntervalPlan.workRange) }
            )
            ValueStepper(
                title: "Rest",
                valueText: plan.restSeconds == 0 ? "None" : IntervalPlan.seconds(plan.restSeconds),
                canDecrement: step(\.restSeconds, by: -1, in: IntervalPlan.restRange) < plan.restSeconds,
                canIncrement: step(\.restSeconds, by: 1, in: IntervalPlan.restRange) > plan.restSeconds,
                onDecrement: { plan.restSeconds = step(\.restSeconds, by: -1, in: IntervalPlan.restRange) },
                onIncrement: { plan.restSeconds = step(\.restSeconds, by: 1, in: IntervalPlan.restRange) }
            )
            ValueStepper(
                title: "Rounds",
                valueText: "\(plan.rounds)",
                canDecrement: CardioStepping.rounds(plan.rounds, by: -1) < plan.rounds,
                canIncrement: CardioStepping.rounds(plan.rounds, by: 1) > plan.rounds,
                onDecrement: { plan.rounds = CardioStepping.rounds(plan.rounds, by: -1) },
                onIncrement: { plan.rounds = CardioStepping.rounds(plan.rounds, by: 1) }
            )
            LabeledContent("Total") {
                Text(DurationFormatting.clock(plan.totalSeconds))
                    .monospacedDigit()
            }
            .font(.headline)
        }
    }

    private func step(_ keyPath: KeyPath<IntervalPlan, Int>, by steps: Int, in range: ClosedRange<Int>) -> Int {
        CardioStepping.intervalSeconds(plan[keyPath: keyPath], by: steps, in: range)
    }
}

/// A titled card on the cardio sheets and the live screen.
struct CardioSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .accessibilityAddTraits(.isHeader)
            content
                .card()
        }
    }
}
