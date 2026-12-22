import SwiftUI

/// "Planned days": seven toggles in the locale's week order.
struct WeekdayPicker: View {
    let selection: Set<Int>
    let onToggle: (Int) -> Void

    private let calendar = Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("Planned days")
            HStack(spacing: Theme.Spacing.xxs) {
                ForEach(calendar.orderedWeekdays, id: \.self) { weekday in
                    dayButton(weekday)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .haptic(.selection, trigger: selection)
    }

    private func dayButton(_ weekday: Int) -> some View {
        let isPlanned = selection.contains(weekday)
        return Button {
            onToggle(weekday)
        } label: {
            Text(symbol(for: weekday, in: calendar.veryShortStandaloneWeekdaySymbols))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
                .foregroundStyle(isPlanned ? Color.white : Color.primary)
                .background(
                    isPlanned ? Theme.Palette.accentFill : Theme.Palette.controlBackground,
                    in: RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        // Plain style: in a Form row, each button gets its own tap.
        .buttonStyle(.plain)
        .accessibilityLabel(symbol(for: weekday, in: calendar.standaloneWeekdaySymbols))
        .accessibilityValue(isPlanned ? "Planned" : "Not planned")
        .accessibilityAddTraits(isPlanned ? .isSelected : [])
    }

    private func symbol(for weekday: Int, in symbols: [String]) -> String {
        symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "\(weekday)"
    }
}
