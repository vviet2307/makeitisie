import Charts
import MakeitisieCore
import SwiftUI

/// The Progress tab's cardio card: this week against the goal and the
/// 12-week average, opening the charts.
struct CardioProgressCard: View {
    let thisWeek: CardioWeek?
    let averageMinutes: Int
    let targetMinutes: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            NavigationLink(value: ProgressTabView.Route.cardio) {
                HStack {
                    ProgressSectionHeader(title: "Cardio", systemImage: "figure.run")
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .frame(minHeight: Theme.Size.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            AdaptiveGrid(columns: 2) {
                StatTile(
                    title: "This week",
                    value: "\(thisWeek?.minutes ?? 0) min",
                    detail: "Goal \(targetMinutes) min"
                )
                StatTile(
                    title: "12-week average",
                    value: "\(averageMinutes) min",
                    detail: "Per week"
                )
            }
        }
        .card()
    }
}

/// Weekly minutes against the goal, weekly distance and average heart rate
/// per session, over the last 12 weeks.
struct CardioProgressView: View {
    @State private var viewModel: CardioProgressViewModel
    @State private var selectedMinutesDate: Date?
    @State private var selectedDistanceDate: Date?
    @State private var selectedHeartRateDate: Date?

    init(services: AppServices) {
        _viewModel = State(initialValue: CardioProgressViewModel(services: services))
    }

    var body: some View {
        List {
            Section {
                AdaptiveGrid(columns: 2, spacing: Theme.Spacing.m) {
                    StatTile(title: "This week", value: "\(viewModel.weeks.last?.minutes ?? 0) min", detail: "Goal \(viewModel.targetMinutes) min")
                    StatTile(title: "12-week average", value: "\(viewModel.averageMinutes) min", detail: "Per week")
                    StatTile(title: "Sessions", value: "\(viewModel.totalSessions)", detail: "Last 12 weeks")
                    StatTile(title: "Weeks on goal", value: "\(viewModel.weeksOnGoal) / \(viewModel.weeks.count)", detail: "\(viewModel.targetMinutes)+ min")
                }
                .padding(.vertical, Theme.Spacing.xs)
            }

            Section("Minutes per week") {
                if viewModel.hasSessions {
                    WeeklyBarChart(
                        title: "Cardio minutes per week",
                        summary: viewModel.minutesChartSummary,
                        weeks: viewModel.weeks,
                        yLabel: "min",
                        fractionDigits: 0,
                        goal: Double(viewModel.targetMinutes),
                        goalLabel: "Goal \(viewModel.targetMinutes) min",
                        value: { Double($0.minutes) },
                        valueText: { "\($0.minutes) min" },
                        selected: viewModel.week(containing: selectedMinutesDate),
                        selectedDate: $selectedMinutesDate
                    )
                    .padding(.vertical, Theme.Spacing.xs)
                } else {
                    ChartNeedsMoreData(value: nil, message: "Finish a cardio session to see your weekly minutes.")
                }
            }

            Section("Distance per week") {
                if viewModel.hasDistance {
                    WeeklyBarChart(
                        title: "Cardio distance per week",
                        summary: viewModel.distanceChartSummary,
                        weeks: viewModel.weeks,
                        yLabel: viewModel.distanceUnit.symbol,
                        fractionDigits: 1,
                        goal: nil,
                        goalLabel: nil,
                        value: { viewModel.distanceValue($0) },
                        valueText: { CardioFormat.distance(km: $0.distanceKm, unit: viewModel.distanceUnit) },
                        selected: viewModel.week(containing: selectedDistanceDate),
                        selectedDate: $selectedDistanceDate
                    )
                    .padding(.vertical, Theme.Spacing.xs)
                } else {
                    ChartNeedsMoreData(value: nil, message: "Add the distance when you finish a session to see this chart.")
                }
            }

            Section {
                if viewModel.heartRates.count >= 2 {
                    HeartRateChart(points: viewModel.heartRates, selectedDate: $selectedHeartRateDate)
                        .padding(.vertical, Theme.Spacing.xs)
                } else {
                    ChartNeedsMoreData(
                        value: viewModel.heartRates.last.map { CardioFormat.heartRate($0.bpm) },
                        message: "Add your average heart rate to two or more sessions to see a trend."
                    )
                }
            } header: {
                Text("Average heart rate")
            } footer: {
                Text("At the same pace, a lower heart rate over the weeks means your fitness is improving.")
            }
        }
        .navigationTitle("Cardio")
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }
}

/// One bar per week, in the single series colour, with an optional dashed
/// goal line and a read-out for the selected week.
private struct WeeklyBarChart: View {
    /// For VoiceOver's Audio Graph.
    let title: String
    let summary: String
    let weeks: [CardioWeek]
    let yLabel: String
    let fractionDigits: Int
    let goal: Double?
    let goalLabel: String?
    let value: (CardioWeek) -> Double
    let valueText: (CardioWeek) -> String
    let selected: CardioWeek?
    @Binding var selectedDate: Date?

    var body: some View {
        Chart {
            ForEach(weeks) { week in
                BarMark(
                    x: .value("Week", week.start, unit: .weekOfYear),
                    y: .value(yLabel, value(week)),
                    width: .fixed(Theme.Chart.barWidth)
                )
                .cornerRadius(Theme.Chart.barCornerRadius)
                .foregroundStyle(Theme.Palette.chartSeries)
                .accessibilityLabel("Week of \(week.start.formatted(.dateTime.day().month(.wide)))")
                .accessibilityValue("\(valueText(week)), \(CardioFormat.sessions(week.sessions))")
            }
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(Theme.Palette.chartMuted)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        if let goalLabel {
                            Text(goalLabel)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityHidden(true)
            }
            if let selected {
                RuleMark(x: .value("Week", selected.start, unit: .weekOfYear))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartReadout(
                            value: valueText(selected),
                            date: selected.start,
                            detail: CardioFormat.sessions(selected.sessions),
                            datePrefix: "Week of"
                        )
                    }
            }
        }
        .chartYAxisLabel(yLabel)
        .chartXSelection(value: $selectedDate)
        .progressChartAxes()
        .frame(height: Theme.Chart.height)
        .accessibilityChartDescriptor(DateChartDescriptor(
            title: title,
            summary: summary,
            valueTitle: title,
            valueUnit: yLabel,
            fractionDigits: fractionDigits,
            series: [
                .init(
                    name: title,
                    isContinuous: false,
                    points: weeks.map { .init(date: $0.start, value: value($0)) }
                ),
            ]
        ))
    }
}

/// Average heart rate per session: a 2 pt line with 8 pt points.
private struct HeartRateChart: View {
    let points: [CardioHeartRatePoint]
    @Binding var selectedDate: Date?

    var body: some View {
        Chart {
            ForEach(points) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("bpm", point.bpm)
                )
                .lineStyle(StrokeStyle(lineWidth: Theme.Chart.lineWidth, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Theme.Palette.chartSeries)
                PointMark(
                    x: .value("Date", point.date),
                    y: .value("bpm", point.bpm)
                )
                .symbolSize(Theme.Chart.pointSize)
                .foregroundStyle(Theme.Palette.chartSeries)
                .accessibilityLabel("\(point.type.displayName), \(point.date.formatted(.dateTime.day().month(.wide)))")
                .accessibilityValue(CardioFormat.heartRate(point.bpm))
            }
            if let selected = points.nearest(to: selectedDate) {
                RuleMark(x: .value("Date", selected.date))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartReadout(
                            value: CardioFormat.heartRate(selected.bpm),
                            date: selected.date,
                            detail: selected.type.displayName
                        )
                    }
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel("bpm")
        .chartXSelection(value: $selectedDate)
        .progressChartAxes()
        .frame(height: Theme.Chart.height)
        .accessibilityChartDescriptor(descriptor)
    }

    private var descriptor: DateChartDescriptor {
        let latest = points.last.map { " Latest \(CardioFormat.heartRate($0.bpm))." } ?? ""
        return DateChartDescriptor(
            title: "Average heart rate per session",
            summary: "\(points.count) sessions with a heart rate.\(latest)",
            valueTitle: "Heart rate",
            valueUnit: "bpm",
            series: [
                .init(
                    name: "Average heart rate",
                    isContinuous: true,
                    points: points.map { .init(date: $0.date, value: Double($0.bpm)) }
                ),
            ]
        )
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        CardioProgressView(services: preview.services)
    }
    .preferredColorScheme(.dark)
}
#endif
