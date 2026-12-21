import Charts
import MakeitisieCore
import SwiftUI

/// One exercise: e1RM, top set and volume charts (reps for bodyweight
/// work), rest statistics and every workout with its records.
struct ExerciseProgressView: View {
    @State private var viewModel: ExerciseProgressViewModel
    @State private var selectedDate: Date?

    init(exercise: Exercise, services: AppServices) {
        _viewModel = State(initialValue: ExerciseProgressViewModel(exercise: exercise, services: services))
    }

    var body: some View {
        List {
            Section {
                if viewModel.metrics.count > 1 {
                    Picker("Chart", selection: $viewModel.metric) {
                        ForEach(viewModel.metrics) { metric in
                            Text(metric.rawValue).tag(metric)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Text(viewModel.metric.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    chart
                }
                .padding(.vertical, Theme.Spacing.xs)
            }

            if let progress = viewModel.progress {
                StatsSection(progress: progress, unit: viewModel.weightUnit)
                HistorySection(sessions: progress.sessions, unit: viewModel.weightUnit)
            }
        }
        .navigationTitle(viewModel.exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert($viewModel.errorAlert)
        .onAppear { viewModel.load() }
        .onChange(of: viewModel.metric) { selectedDate = nil }
    }

    @ViewBuilder
    private var chart: some View {
        let points = viewModel.points
        if points.count < 2 {
            ChartNeedsMoreData(
                value: points.last.map { viewModel.valueText($0.value) },
                message: points.isEmpty ? "No workouts to chart yet." : "Log another workout to see a trend."
            )
        } else {
            ExerciseChart(
                points: points,
                metric: viewModel.metric,
                unit: viewModel.weightUnit,
                unitLabel: viewModel.unitLabel,
                selectedDate: $selectedDate
            )
        }
    }
}

/// Levels (e1RM, top set) as a line with points; totals (volume, reps) as
/// bars from zero. One series, one hue.
private struct ExerciseChart: View {
    let points: [ExerciseProgress.Point]
    let metric: ExerciseProgressViewModel.Metric
    let unit: WeightUnit
    let unitLabel: String
    @Binding var selectedDate: Date?

    private var isTotal: Bool { metric.isTotal }

    private func valueText(_ value: Double) -> String {
        ExerciseProgressViewModel.valueText(value, metric: metric, unit: unit)
    }

    var body: some View {
        Chart {
            ForEach(points) { point in
                if isTotal {
                    BarMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(unitLabel, point.value),
                        width: .fixed(Theme.Chart.barWidth)
                    )
                    .cornerRadius(Theme.Chart.barCornerRadius)
                    .foregroundStyle(Theme.Palette.chartSeries)
                    .accessibilityLabel(point.date.formatted(.dateTime.day().month(.wide).year()))
                    .accessibilityValue(valueText(point.value))
                } else {
                    LineMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(unitLabel, point.value)
                    )
                    .lineStyle(StrokeStyle(lineWidth: Theme.Chart.lineWidth, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.Palette.chartSeries)
                    PointMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value(unitLabel, point.value)
                    )
                    .symbolSize(Theme.Chart.pointSize)
                    .foregroundStyle(Theme.Palette.chartSeries)
                    .accessibilityLabel(point.date.formatted(.dateTime.day().month(.wide).year()))
                    .accessibilityValue(valueText(point.value))
                }
            }
            if let selected = points.nearest(to: selectedDate) {
                RuleMark(x: .value("Date", selected.date, unit: .day))
                    .foregroundStyle(Color.secondary.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        ChartReadout(value: valueText(selected.value), date: selected.date)
                    }
            }
        }
        .chartYScale(domain: .automatic(includesZero: isTotal))
        .chartYAxisLabel(unitLabel)
        .chartXSelection(value: $selectedDate)
        .progressChartAxes()
        .frame(height: Theme.Chart.height)
        .accessibilityChartDescriptor(descriptor)
    }

    private var descriptor: DateChartDescriptor {
        let values = points.map(\.value)
        var summary = points.count == 1 ? "1 workout." : "\(points.count) workouts."
        if let latest = values.last, let best = values.max() {
            summary += " Latest \(valueText(latest)), best \(valueText(best))."
        }
        return DateChartDescriptor(
            title: metric.title,
            summary: summary,
            valueTitle: metric.title,
            valueUnit: metric == .reps ? "reps" : unit.symbol,
            fractionDigits: metric == .estimatedOneRepMax || metric == .topSet ? 1 : 0,
            series: [
                .init(
                    name: metric.title,
                    isContinuous: !isTotal,
                    points: points.map { .init(date: $0.date, value: $0.value) }
                ),
            ]
        )
    }
}

/// Best e1RM (or best set for bodyweight work), workouts, average rest and
/// the share of rests inside the range.
private struct StatsSection: View {
    let progress: ExerciseProgress
    let unit: WeightUnit

    var body: some View {
        Section("Stats") {
            if let best = progress.bestEstimate {
                LabeledContent("Best e1RM") {
                    Text("\(ProgressFormat.weight(best.value, unit: unit)) · \(best.date.formatted(.dateTime.day().month(.abbreviated).year()))")
                        .monospacedDigit()
                }
            } else if let bestReps = progress.sessions.flatMap(\.sets).map(\.reps).max() {
                LabeledContent("Most reps in a set", value: "\(bestReps)")
            }
            LabeledContent("Workouts", value: "\(progress.sessions.count)")
            if let averageRest = progress.averageRest {
                LabeledContent("Average rest", value: DurationFormatting.clock(averageRest))
                    .monospacedDigit()
            }
            if let share = progress.restedInRange {
                LabeledContent("Rested in range", value: "\(share.percent) % · \(share.inRange) of \(share.measured) sets")
                    .monospacedDigit()
            }
        }
    }
}

/// Every workout, newest first, with its sets and the records it set.
private struct HistorySection: View {
    let sessions: [ExerciseProgress.Session]
    let unit: WeightUnit

    var body: some View {
        Section("History") {
            ForEach(sessions) { session in
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    HStack(alignment: .firstTextBaseline) {
                        // No weekday: it doesn't fit next to two badges.
                        Text(session.date, format: .dateTime.day().month(.abbreviated).year())
                            .font(.body.weight(.semibold))
                        Spacer()
                        ForEach(session.records, id: \.self) { kind in
                            TagView(text: kind.badgeTitle, systemImage: "trophy.fill", tint: Theme.Palette.personalRecord)
                        }
                    }
                    Text(PerformedSetFormatter.summary(of: session.sets, unit: unit))
                        .font(.subheadline)
                        .monospacedDigit()
                    Text(detail(for: session))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.vertical, Theme.Spacing.xxs)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// "e1RM 82.5 kg · Volume 3,450 kg", or "24 reps" for bodyweight work.
    private func detail(for session: ExerciseProgress.Session) -> String {
        guard let estimate = session.bestEstimateKg else {
            return "\(session.totalReps) reps"
        }
        let volume = unit.fromKilograms(session.volumeKg).formatted(.number.precision(.fractionLength(0)))
        return "e1RM \(ProgressFormat.weight(estimate, unit: unit)) · Volume \(volume) \(unit.symbol)"
    }
}

extension PersonalRecord.Kind {
    /// Short badge text for history rows.
    var badgeTitle: String {
        switch self {
        case .weight: "Weight PR"
        case .reps: "Rep PR"
        case .estimatedOneRepMax: "e1RM PR"
        }
    }
}

/// Strength numbers for display.
enum ProgressFormat {
    /// "82.5 kg": at most one decimal in the user's unit.
    static func weight(_ kilograms: Double, unit: WeightUnit) -> String {
        "\(unit.fromKilograms(kilograms).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))) \(unit.symbol)"
    }
}
