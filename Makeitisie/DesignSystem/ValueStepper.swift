import SwiftUI

/// Large − value + control for gym use: 56 pt buttons that repeat while held,
/// a big monospaced value, a selection haptic per step, and a single
/// adjustable element for VoiceOver. At accessibility text sizes the value
/// sits above two full-width buttons, so it never shrinks or truncates.
struct ValueStepper: View {
    let title: String
    let valueText: String
    var caption: String?
    let canDecrement: Bool
    let canIncrement: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void
    /// Makes the value itself a button, to type it instead.
    var onTypeValue: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if Theme.Layout.isAccessibilityLayout(dynamicTypeSize) {
                VStack(spacing: Theme.Spacing.s) {
                    valueBlock
                    HStack(spacing: Theme.Spacing.s) {
                        decrementButton(fillsWidth: true)
                        incrementButton(fillsWidth: true)
                    }
                }
            } else {
                HStack(spacing: Theme.Spacing.s) {
                    decrementButton(fillsWidth: false)
                    valueBlock
                    incrementButton(fillsWidth: false)
                }
            }
        }
        .haptic(.selection, trigger: valueText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(caption.map { "\(valueText), \($0)" } ?? valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where canIncrement:
                onIncrement()
            case .decrement where canDecrement:
                onDecrement()
            default:
                break
            }
        }
        .accessibilityActions {
            if let onTypeValue {
                Button("Type a value", action: onTypeValue)
            }
        }
    }

    @ViewBuilder
    private var valueBlock: some View {
        if let onTypeValue {
            Button(action: onTypeValue) {
                valueLabel
                    .frame(minHeight: Theme.Size.primaryTapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            valueLabel
        }
    }

    private var valueLabel: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(valueText)
                .font(.title.bold())
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            if let caption {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func decrementButton(fillsWidth: Bool) -> some View {
        StepperButton(systemImage: "minus", isEnabled: canDecrement, fillsWidth: fillsWidth, action: onDecrement)
    }

    private func incrementButton(fillsWidth: Bool) -> some View {
        StepperButton(systemImage: "plus", isEnabled: canIncrement, fillsWidth: fillsWidth, action: onIncrement)
    }
}

/// A `ValueStepper` for a value that can be left out: an "Add …" button
/// until there is a value, then the stepper with a Remove button.
struct OptionalValueStepper: View {
    let title: String
    /// Defaults to "Add speed" for the title "Speed".
    var addTitle: String?
    /// `nil` while the value is left out.
    let valueText: String?
    var caption: String?
    let canDecrement: Bool
    let canIncrement: Bool
    let onAdd: () -> Void
    let onRemove: () -> Void
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        if let valueText {
            VStack(spacing: 0) {
                ValueStepper(
                    title: title,
                    valueText: valueText,
                    caption: caption,
                    canDecrement: canDecrement,
                    canIncrement: canIncrement,
                    onDecrement: onDecrement,
                    onIncrement: onIncrement
                )
                Button(action: onRemove) {
                    Text("Remove")
                        .font(.footnote.weight(.semibold))
                        .frame(minWidth: Theme.Size.minimumTapTarget, minHeight: Theme.Size.minimumTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Remove \(title)")
            }
        } else {
            Button(action: onAdd) {
                Label(addTitle ?? "Add \(title.lowercased())", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
        }
    }
}

private struct StepperButton: View {
    let systemImage: String
    let isEnabled: Bool
    /// Full width in the stacked accessibility layout; 56 pt square otherwise.
    let fillsWidth: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.bold))
                .frame(
                    minWidth: Theme.Size.primaryTapTarget,
                    maxWidth: fillsWidth ? .infinity : Theme.Size.primaryTapTarget,
                    minHeight: Theme.Size.primaryTapTarget
                )
                .background(
                    Theme.Palette.controlBackground,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
    }
}

/// An optional value with a settable `isPresented`, so alerts and dialogs can
/// bind to `$state.isPresented` and receive the value via `presenting:`.
struct PresentedItem<Item> {
    var item: Item?

    var isPresented: Bool {
        get { item != nil }
        set { if !newValue { item = nil } }
    }

    mutating func present(_ item: Item) {
        self.item = item
    }
}
