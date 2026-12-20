import MakeitisieCore
import SwiftUI

/// Calories left as a ring, protein to go and fat left as bars. Calories and
/// fat are caps; protein is a goal to reach.
struct MacroSummaryView: View {
    let budget: MacroBudget
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.m))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Theme.Spacing.m))
        layout {
            CaloriesRing(budget: budget)
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                MacroMeter(
                    title: "Protein",
                    amount: "\(Macros.grams(budget.eaten.proteinG)) / \(budget.targets.proteinG) g",
                    progress: budget.proteinProgress,
                    line: budget.proteinLine(),
                    status: budget.isProteinGoalHit ? .goalHit : .normal
                )
                MacroMeter(
                    title: "Fat",
                    amount: "\(Macros.grams(budget.eaten.fatG)) / \(budget.targets.fatG) g",
                    progress: budget.fatProgress,
                    line: budget.fatLine(),
                    status: budget.isOverFat ? .over : .normal
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Spacing.xs)
    }
}

private struct CaloriesRing: View {
    static let diameter: CGFloat = 116
    static let lineWidth: CGFloat = 12

    let budget: MacroBudget

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            ZStack {
                Circle()
                    .stroke(Theme.Palette.controlBackground, lineWidth: Self.lineWidth)
                Circle()
                    .trim(from: 0, to: budget.kcalProgress)
                    .stroke(tint, style: StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    if budget.isOverCalories {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.Palette.macroOver)
                    }
                    Text(abs(budget.kcalLeft).formatted())
                        .font(.title2.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(budget.isOverCalories ? "kcal over" : "kcal left")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(Theme.Spacing.m)
            }
            .frame(width: Self.diameter, height: Self.diameter)

            VStack(spacing: 0) {
                Text("\(budget.eaten.kcal.formatted()) / \(budget.kcalAllowance.formatted()) kcal")
                if budget.addedBackKcal > 0 {
                    Text("incl. +\(budget.addedBackKcal.formatted()) cardio")
                }
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .animation(.snappy, value: budget.kcalProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories")
        .accessibilityValue(spokenValue)
    }

    private var spokenValue: String {
        let eaten = "\(budget.caloriesLine()). \(budget.eaten.kcal.formatted()) of \(budget.kcalAllowance.formatted()) eaten."
        guard budget.addedBackKcal > 0 else { return eaten }
        return "\(eaten) Includes \(budget.addedBackKcal.formatted()) added back from cardio."
    }

    private var tint: Color {
        budget.isOverCalories ? Theme.Palette.macroOver : Theme.Palette.macroMeter
    }
}

private struct MacroMeter: View {
    enum Status {
        case normal
        case over
        case goalHit
    }

    let title: String
    /// "65 / 150 g"
    let amount: String
    let progress: Double
    /// "85 g protein to go"
    let line: String
    let status: Status

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: Theme.Spacing.xs)
                Text(amount)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            MeterBar(progress: progress, tint: tint)
            HStack(spacing: Theme.Spacing.xxs) {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(tint)
                }
                Text(line)
            }
            .font(.caption.weight(.medium))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(line). \(amount).")
    }

    private var tint: Color {
        switch status {
        case .normal: Theme.Palette.macroMeter
        case .over: Theme.Palette.macroOver
        case .goalHit: Theme.Palette.macroGoalHit
        }
    }

    private var icon: String? {
        switch status {
        case .normal: nil
        case .over: "exclamationmark.triangle.fill"
        case .goalHit: "checkmark.circle.fill"
        }
    }
}

private struct MeterBar: View {
    static let height: CGFloat = 8

    let progress: Double
    let tint: Color

    var body: some View {
        Capsule()
            .fill(Theme.Palette.controlBackground)
            .frame(height: Self.height)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(tint)
                        .frame(width: proxy.size.width * min(max(progress, 0), 1))
                }
            }
            .animation(.snappy, value: progress)
    }
}

/// Shown until targets exist: what they unlock and where to set them.
struct SetTargetsRow: View {
    let eaten: Macros

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.s) {
            Image(systemName: "target")
                .font(.title2)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text("Set your targets")
                    .font(.headline)
                Text("See calories left, protein to go and fat left. Enter them by hand or let the calculator suggest them.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if eaten != .zero {
                    Text("Eaten: \(eaten.summary())")
                        .font(.caption)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    List {
        MacroSummaryView(budget: MacroBudget(
            targets: MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60),
            eaten: Macros(kcal: 760, proteinG: 65, fatG: 38)
        ))
        MacroSummaryView(budget: MacroBudget(
            targets: MacroTargets(kcal: 2_000, proteinG: 150, fatG: 60),
            eaten: Macros(kcal: 2_120, proteinG: 162, fatG: 65)
        ))
        SetTargetsRow(eaten: Macros(kcal: 320, proteinG: 30, fatG: 12))
    }
    .preferredColorScheme(.dark)
}
#endif
