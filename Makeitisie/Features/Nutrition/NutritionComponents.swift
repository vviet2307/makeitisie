import MakeitisieCore
import SwiftUI

/// "‹ Today ›": earlier days only, never past today. The title jumps back
/// to today.
struct DaySwitcher: View {
    let title: String
    let isToday: Bool
    let canShowPrevious: Bool
    let canShowNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onToday: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            arrow(systemImage: "chevron.left", label: "Previous day", isEnabled: canShowPrevious, action: onPrevious)

            Button(action: onToday) {
                VStack(spacing: 0) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    if !isToday {
                        Text("Back to today")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isToday)
            .accessibilityLabel(title)
            .accessibilityHint(isToday ? Text("") : Text("Goes back to today"))

            arrow(systemImage: "chevron.right", label: "Next day", isEnabled: canShowNext, action: onNext)
        }
        .haptic(.selection, trigger: title)
    }

    private func arrow(systemImage: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.headline)
                .frame(width: Theme.Size.minimumTapTarget, height: Theme.Size.minimumTapTarget)
                .background(Theme.Palette.controlBackground, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

/// Saved foods as chips: one tap adds, touch and hold removes.
struct RecentFoodsRow: View {
    let foods: [SavedFood]
    let onAdd: (SavedFood) -> Void
    let onRemove: (SavedFood) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Theme.Spacing.xs) {
                ForEach(foods) { food in
                    Button {
                        onAdd(food)
                    } label: {
                        FoodChip(food: food)
                    }
                    .buttonStyle(FoodChipButtonStyle())
                    .contextMenu {
                        Button(role: .destructive) {
                            onRemove(food)
                        } label: {
                            Label("Remove from My foods", systemImage: "trash")
                        }
                    }
                    .accessibilityLabel("Add \(food.name)")
                    .accessibilityValue(food.macros.summary())
                    .accessibilityAction(named: "Remove from My foods") {
                        onRemove(food)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
        }
    }
}

private struct FoodChip: View {
    let food: SavedFood

    /// Chip widths grow with the text, so names stay readable.
    @ScaledMetric(relativeTo: .subheadline) private var minWidth: CGFloat = 96
    @ScaledMetric(relativeTo: .subheadline) private var maxWidth: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(food.name)
                .font(.subheadline.weight(.semibold))
                .adaptiveLineLimit(1)
            Text(NutritionFormat.kcal(food.kcal))
                .font(.caption)
                .monospacedDigit()
            Text(NutritionFormat.proteinAndFat(food.macros))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: minWidth, maxWidth: maxWidth, minHeight: Theme.Size.primaryTapTarget, alignment: .leading)
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, Theme.Spacing.xs)
        .background(Theme.Palette.controlBackground, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

/// Each chip handles its own tap inside a list row.
private struct FoodChipButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One logged food: name and time, calories, protein and fat.
struct FoodEntryRow: View {
    let entry: FoodEntry

    var body: some View {
        AdaptiveStack(verticalAlignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName)
                    .font(.body.weight(.medium))
                Text(entry.loggedAt, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: Theme.Spacing.xs)
            VStack(alignment: .trailing, spacing: 2) {
                Text(NutritionFormat.kcal(entry.kcal))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                Text(NutritionFormat.proteinAndFat(entry.macros))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: Theme.Size.minimumTapTarget)
        .accessibilityElement(children: .combine)
    }
}

/// "Added Greek yogurt · Undo" after a one-tap add.
struct FoodUndoToast: View {
    let foodName: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.Palette.completed)
            Text("Added \(foodName)")
                .font(.subheadline.weight(.semibold))
                .adaptiveLineLimit(1)
            Spacer(minLength: Theme.Spacing.xs)
            Button("Undo", action: onUndo)
                .font(.subheadline.weight(.bold))
                .frame(minWidth: Theme.Size.minimumTapTarget, minHeight: Theme.Size.minimumTapTarget)
        }
        .padding(.leading, Theme.Spacing.m)
        .padding(.trailing, Theme.Spacing.xs)
        .background(.thickMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
    }
}

/// A warning with its icon, so the colour is never the only signal.
struct NutritionWarningLabel: View {
    let message: String

    var body: some View {
        Label {
            Text(message)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.Palette.macroOver)
        }
    }
}

/// Calories burned in cardio that day, kept apart from the target unless
/// a share is added back in Settings.
struct CardioBurnRow: View {
    let cardioKcal: Int
    let addBack: CardioKcalAddBack

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(cardioKcal > 0 ? "Cardio ≈ \(cardioKcal.formatted()) kcal burned" : "No cardio on this day")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: "flame")
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        guard cardioKcal > 0 else {
            return "Cardio calories show here, kept apart from your calorie target."
        }
        let added = addBack.addedKcal(of: cardioKcal)
        guard added > 0 else {
            return "Not added to your calorie target. \(CardioFormat.accuracyNote)"
        }
        return "\(addBack.displayName) added back: +\(added.formatted()) kcal to the target. Protein stays the same. \(CardioFormat.accuracyNote)"
    }
}
