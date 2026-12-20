import MakeitisieCore
import SwiftUI

/// Attendance: streak and week stats over a month grid. Days up to today
/// can be tapped to mark them.
struct AttendanceCardView: View {
    let month: AttendanceMonth
    let streaks: AttendanceStreaks
    let week: WeekAttendance
    let canShowPreviousMonth: Bool
    let canShowNextMonth: Bool
    let onPreviousMonth: () -> Void
    let onNextMonth: () -> Void
    let onSelect: (AttendanceMonth.Day) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                StatTile(title: "Streak", value: Self.days(streaks.current))
                StatTile(title: "Best", value: Self.days(streaks.best))
                StatTile(
                    title: "This week",
                    value: "\(week.done) / \(week.target)",
                    detail: week.isTargetMet ? "Target met" : "Gym days"
                )
            }

            MonthHeader(
                start: month.start,
                canShowPrevious: canShowPreviousMonth,
                canShowNext: canShowNextMonth,
                onPrevious: onPreviousMonth,
                onNext: onNextMonth
            )

            MonthGrid(month: month, onSelect: onSelect)

            AttendanceLegend()
        }
        .card()
    }

    private static func days(_ count: Int) -> String {
        count == 1 ? "1 day" : "\(count) days"
    }
}

private struct MonthHeader: View {
    let start: Date
    let canShowPrevious: Bool
    let canShowNext: Bool
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        HStack {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .frame(width: Theme.Size.minimumTapTarget, height: Theme.Size.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!canShowPrevious)
            .accessibilityLabel("Previous month")

            Spacer()
            Text(start, format: .dateTime.month(.wide).year())
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .frame(width: Theme.Size.minimumTapTarget, height: Theme.Size.minimumTapTarget)
                    .contentShape(Rectangle())
            }
            .disabled(!canShowNext)
            .accessibilityLabel("Next month")
        }
        .font(.body.weight(.semibold))
    }
}

private struct MonthGrid: View {
    let month: AttendanceMonth
    let onSelect: (AttendanceMonth.Day) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(Array(month.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
            ForEach(0..<month.leadingBlanks, id: \.self) { _ in
                Color.clear
                    .frame(height: DayCell.height)
                    .accessibilityHidden(true)
            }
            ForEach(month.days) { day in
                DayCell(day: day) { onSelect(day) }
            }
        }
    }
}

private struct DayCell: View {
    static let height: CGFloat = 48

    let day: AttendanceMonth.Day
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 2) {
                Text("\(day.number)")
                    .font(.subheadline.weight(day.isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(numberStyle)
                marker
                    .frame(height: 14)
            }
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .background(background)
            .overlay {
                if day.isToday {
                    RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!day.isMarkable)
        .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(day.state.accessibilityText + (day.isToday ? ", today" : ""))
        .accessibilityHint(day.isMarkable ? Text("Double-tap to mark the day.") : Text(""))
    }

    @ViewBuilder
    private var marker: some View {
        switch day.state {
        case let .went(kind):
            Image(systemName: kind.symbolName)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.Palette.attendanceWent)
        case .missed:
            Image(systemName: "xmark")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.Palette.attendanceMissed)
        case .rest:
            Image(systemName: "moon.zzz.fill")
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .pending, .planned:
            Circle()
                .strokeBorder(Color.secondary, lineWidth: 1.5)
                .frame(width: 7, height: 7)
        case .open, .untracked:
            Color.clear
        }
    }

    private var numberStyle: Color {
        switch day.state {
        case .untracked: Color.secondary.opacity(0.6)
        case .planned, .open: day.isMarkable ? Color.primary : Color.secondary
        default: Color.primary
        }
    }

    @ViewBuilder
    private var background: some View {
        switch day.state {
        case .went:
            RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                .fill(Theme.Palette.attendanceWent.opacity(0.18))
        case .missed:
            RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                .fill(Theme.Palette.attendanceMissed.opacity(0.14))
        default:
            Color.clear
        }
    }
}

/// What the calendar marks mean; identity never rests on colour alone.
private struct AttendanceLegend: View {
    private struct Item: Identifiable {
        let symbol: String
        let title: String
        let tint: Color

        var id: String { title }
    }

    private let items = [
        Item(symbol: AttendanceKind.lift.symbolName, title: "Lift", tint: Theme.Palette.attendanceWent),
        Item(symbol: AttendanceKind.cardio.symbolName, title: "Cardio", tint: Theme.Palette.attendanceWent),
        Item(symbol: AttendanceKind.both.symbolName, title: "Both", tint: Theme.Palette.attendanceWent),
        Item(symbol: "moon.zzz.fill", title: "Rest", tint: .secondary),
        Item(symbol: "xmark", title: "Missed", tint: Theme.Palette.attendanceMissed),
        Item(symbol: "circle", title: "Planned", tint: .secondary),
    ]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) { entries }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: Theme.Spacing.xs) {
                entries
            }
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }

    private var entries: some View {
        ForEach(items) { item in
            HStack(spacing: Theme.Spacing.xxs) {
                Image(systemName: item.symbol)
                    .foregroundStyle(item.tint)
                Text(item.title)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension AttendanceKind {
    var symbolName: String {
        switch self {
        case .lift: "dumbbell.fill"
        case .cardio: "figure.run"
        case .both: "bolt.heart.fill"
        }
    }

    var title: String {
        switch self {
        case .lift: "Lift"
        case .cardio: "Cardio"
        case .both: "Lift + cardio"
        }
    }
}

private extension AttendanceDayState {
    var accessibilityText: String {
        switch self {
        case let .went(kind): "Went, \(kind.title)"
        case .rest: "Rest day"
        case .missed: "Missed"
        case .pending: "Planned, not trained yet"
        case .planned: "Planned"
        case .open: "No plan"
        case .untracked: "Before tracking started"
        }
    }
}

extension AttendanceMark {
    /// The dialog button. On a day with a logged workout the only mark adds
    /// the other kind of training.
    func title(onLoggedDay: Bool) -> String {
        switch self {
        case let .went(kind) where onLoggedDay:
            "Also did \(kind.title.lowercased())"
        case let .went(kind):
            "Went: \(kind.title.lowercased())"
        case .rest:
            "Rest or skipped"
        case .clear:
            "Clear mark"
        }
    }
}
