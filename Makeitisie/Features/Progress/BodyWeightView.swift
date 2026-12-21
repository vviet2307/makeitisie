import Charts
import MakeitisieCore
import SwiftUI

/// The Progress tab's body-weight card: latest, 7-day average, change and
/// weekly rate, with a Log button.
struct BodyWeightCard: View {
    let trend: BodyWeightTrend
    let unit: WeightUnit
    let onLog: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            NavigationLink(value: ProgressTabView.Route.bodyWeight) {
                HStack {
                    ProgressSectionHeader(title: "Body weight", systemImage: "scalemass")
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .frame(minHeight: Theme.Size.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let latest = trend.latest {
                BodyWeightStats(trend: trend, latest: latest, unit: unit)
            } else {
                Text("No weigh-ins yet. Log one to start your trend.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button(action: onLog) {
                Label("Log weight", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minimumTapTarget)
            }
            .buttonStyle(.bordered)
        }
        .card()
    }
}

/// Latest, 7-day average, change since the first weigh-in, weekly rate.
private struct BodyWeightStats: View {
    let trend: BodyWeightTrend
    let latest: BodyWeightTrend.Day
    let unit: WeightUnit

    var body: some View {
        AdaptiveGrid(columns: 2, spacing: Theme.Spacing.m) {
            StatTile(
                title: "Latest",
                value: BodyWeightFormat.weight(latest.kg, unit: unit),
                detail: latest.date.formatted(.dateTime.day().month(.abbreviated))
            )
            StatTile(title: "7-day average", value: BodyWeightFormat.weight(latest.averageKg, unit: unit))
            StatTile(
                title: "Change",
                value: trend.changeKg.map { BodyWeightFormat.change($0, unit: unit) } ?? "–",
                detail: "Since first weigh-in"
            )
            StatTile(
                title: "Weekly rate",
                value: trend.weeklyRateKg.map { BodyWeightFormat.change($0, unit: unit, suffix: "/wk") } ?? "–",
                detail: trend.weeklyRateKg == nil ? "Needs a week of weigh-ins" : "Last 4 weeks"
            )
        }
    }
}

/// Body-weight history: chart with daily weigh-ins and the 7-day average,
/// stats, and every weigh-in (swipe to delete).
struct BodyWeightView: View {
    private let services: AppServices
    @State private var viewModel: BodyWeightViewModel
    @State private var isLogging = false
    @State private var selectedDate: Date?

    init(services: AppServices) {
        self.services = services
        _viewModel = State(initialValue: BodyWeightViewModel(services: services))
    }

    var body: some View {
        List {
            Section {
                Picker("Range", selection: $viewModel.range) {
                    ForEach(BodyWeightViewModel.Range.allCases) { range in
                        Text(range.rawValue).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)

                chart
                    .padding(.vertical, Theme.Spacing.xs)
            }

            if let latest = viewModel.trend.latest {
                Section {
                    BodyWeightStats(trend: viewModel.trend, latest: latest, unit: viewModel.weightUnit)
                        .padding(.vertical, Theme.Spacing.xs)
                }
            }

            Section("Weigh-ins") {
                if viewModel.entries.isEmpty {
                    EmptyRowText("No weigh-ins yet. Log one to start your trend.")
                }
                ForEach(viewModel.entries) { day in
                    LabeledContent {
                        Text(BodyWeightFormat.weight(day.kg, unit: viewModel.weightUnit))
                            .monospacedDigit()
                    } label: {
                        Text(day.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
                    }
                    .frame(minHeight: Theme.Size.minimumTapTarget)
                }
                .onDelete { offsets in
                    let entries = viewModel.entries
                    for index in offsets where entries.indices.contains(index) {
                        viewModel.delete(entries[index])
                    }
                }
            }
        }
        .navigationTitle("Body weight")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isLogging = true
                } label: {
                    Label("Log weight", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isLogging) {
            LogWeightSheet(
                source: services.bodyWeight,
                unit: viewModel.weightUnit,
                lastKilograms: viewModel.lastLoggedKilograms,
                onSaved: { viewModel.load() }
            )
        }
        .haptic(.delete, trigger: viewModel.deletedCount)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
    }

    @ViewBuilder
    private var chart: some View {
        let days = viewModel.visibleDays()
        if days.count < 2 {
            ChartNeedsMoreData(
                value: days.last.map { BodyWeightFormat.weight($0.kg, unit: viewModel.weightUnit) },
                message: days.isEmpty ? "No weigh-ins in this range." : "Log one more weigh-in to see a trend."
            )
        } else {
            BodyWeightChart(days: days, unit: viewModel.weightUnit, selectedDate: $selectedDate)
        }
    }
}

/// Daily weigh-ins as muted dots under the 7-day average line.
private struct BodyWeightChart: View {
    let days: [BodyWeightTrend.Day]
    let unit: WeightUnit
    @Binding var selectedDate: Date?

    private static let daily = "Daily"
    private static let average = "7-day average"

    var body: some View {
        Chart {
            ForEach(days) { day in
                PointMark(
                    x: .value("Date", day.date, unit: .day),
                    y: .value("Weight", unit.fromKilograms(day.kg))
                )
                .symbolSize(Theme.Chart.pointSize)
                .foregroundStyle(by: .value("Series", Self.daily))
                .accessibilityLabel(day.date.formatted(.dateTime.day().month(.wide)))
                .accessibilityValue(BodyWeightFormat.weight(day.kg, unit: unit))
            }
            ForEach(days) { day in
                LineMark(
                    x: .value("Date", day.date, unit: .day),
                    y: .value("Weight", unit.fromKilograms(day.averageKg))
                )
                .foregroundStyle(by: .value("Series", Self.average))
                .lineStyle(StrokeStyle(lineWidth: Theme.Chart.lineWidth, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
                .accessibilityLabel(day.date.formatted(.dateTime.day().month(.wide)))
                .accessibilityValue("7-day average \(BodyWeightFormat.weight(day.averageKg, unit: unit))")
            }
            if let selected = days.nearest(to: selectedDate) {
                RuleMark(x: .value("Date", selected.date, unit: .day))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartReadout(
                            value: BodyWeightFormat.weight(selected.kg, unit: unit),
                            date: selected.date,
                            detail: "7-day avg \(BodyWeightFormat.weight(selected.averageKg, unit: unit))"
                        )
                    }
            }
        }
        .chartForegroundStyleScale([Self.daily: Theme.Palette.chartMuted, Self.average: Theme.Palette.chartSeries])
        .chartLegend(position: .top, alignment: .leading)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(unit.symbol)
        .chartXSelection(value: $selectedDate)
        .progressChartAxes()
        .frame(height: Theme.Chart.height)
        .accessibilityChartDescriptor(descriptor)
    }

    private var descriptor: DateChartDescriptor {
        let summary = days.last.map { latest in
            "\(days.count) weigh-ins. Latest \(BodyWeightFormat.weight(latest.kg, unit: unit)), "
                + "7-day average \(BodyWeightFormat.weight(latest.averageKg, unit: unit))."
        } ?? "No weigh-ins."
        return DateChartDescriptor(
            title: "Body weight",
            summary: summary,
            valueTitle: "Weight",
            valueUnit: unit.symbol,
            fractionDigits: 1,
            series: [
                .init(
                    name: Self.daily,
                    isContinuous: false,
                    points: days.map { .init(date: $0.date, value: unit.fromKilograms($0.kg)) }
                ),
                .init(
                    name: Self.average,
                    isContinuous: true,
                    points: days.map { .init(date: $0.date, value: unit.fromKilograms($0.averageKg)) }
                ),
            ]
        )
    }
}

#if DEBUG
#Preview {
    let preview = PreviewEnvironment.make()
    return NavigationStack {
        BodyWeightView(services: preview.services)
    }
    .preferredColorScheme(.dark)
}
#endif
