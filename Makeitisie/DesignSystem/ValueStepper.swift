import SwiftUI

/// Large − value + control for gym use: 56 pt buttons that repeat while held,
/// a big monospaced value, a selection haptic per step, and a single
/// adjustable element for VoiceOver.
struct ValueStepper: View {
    let title: String
    let valueText: String
    var caption: String?
    let canDecrement: Bool
    let canIncrement: Bool
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            StepperButton(systemImage: "minus", isEnabled: canDecrement, action: onDecrement)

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
            .frame(maxWidth: .infinity)

            StepperButton(systemImage: "plus", isEnabled: canIncrement, action: onIncrement)
        }
        .sensoryFeedback(.selection, trigger: valueText)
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
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.bold))
                .frame(width: Theme.Size.primaryTapTarget, height: Theme.Size.primaryTapTarget)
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
