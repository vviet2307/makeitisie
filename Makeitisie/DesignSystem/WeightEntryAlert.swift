import MakeitisieCore
import SwiftUI

/// Types a set's weight instead of stepping to it: the way in when the
/// value is far off, like the first set of a new exercise.
private struct WeightEntryAlert: ViewModifier {
    @Binding var isPresented: Bool
    let kilograms: Double
    let unit: WeightUnit
    let onEnter: (Double) -> Void

    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, isPresented in
                if isPresented {
                    text = WeightEntry.text(fromKilograms: kilograms, unit: unit)
                }
            }
            .alert("Weight in \(unit.symbol)", isPresented: $isPresented) {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Set") {
                    // Checked here, not by disabling the button: alerts
                    // don't reliably update a button while text is typed.
                    if let typed = WeightEntry.kilograms(from: text, unit: unit) {
                        onEnter(typed)
                    } else {
                        Haptic.error.play()
                    }
                }
            } message: {
                Text("Up to \(WeightFormatter.string(fromKilograms: WeightStepper.maximumKilograms, unit: unit)).")
            }
    }
}

extension View {
    func weightEntryAlert(
        isPresented: Binding<Bool>,
        kilograms: Double,
        unit: WeightUnit,
        onEnter: @escaping (Double) -> Void
    ) -> some View {
        modifier(WeightEntryAlert(isPresented: isPresented, kilograms: kilograms, unit: unit, onEnter: onEnter))
    }
}

/// Optional RIR, 0 to 4+.
struct RepsInReservePicker: View {
    @Binding var selection: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text("Reps in reserve (optional)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Reps in reserve", selection: $selection) {
                Text("–").tag(Int?.none)
                ForEach(SetLoggingLimits.rir, id: \.self) { value in
                    Text(value == SetLoggingLimits.rir.upperBound ? "\(value)+" : "\(value)")
                        .tag(Int?.some(value))
                }
            }
            .pickerStyle(.segmented)
        }
    }
}
