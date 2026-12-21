import Accessibility
import Charts
import SwiftUI

/// A labelled number: "Streak · 5 days".
struct StatTile: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            Text(value)
                .font(.title2.bold())
                .monospacedDigit()
                .adaptiveLineLimit(1)
                .minimumScaleFactor(0.7)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .adaptiveLineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Section heading inside the Progress screens.
struct ProgressSectionHeader: View {
    let title: String
    var systemImage: String?

    var body: some View {
        Group {
            if let systemImage {
                Label(title, systemImage: systemImage)
            } else {
                Text(title)
            }
        }
        .font(.title3.weight(.semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Shown instead of a chart with fewer than two points: a trend needs two.
struct ChartNeedsMoreData: View {
    /// The one value there is, if any.
    let value: String?
    let message: String

    var body: some View {
        VStack(spacing: Theme.Spacing.xs) {
            if let value {
                Text(value)
                    .font(.title.bold())
                    .monospacedDigit()
            }
            Label(message, systemImage: "chart.line.uptrend.xyaxis")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
        .accessibilityElement(children: .combine)
    }
}

/// The hover read-out over a selected chart point: value, then date.
struct ChartReadout: View {
    let value: String
    let date: Date
    var detail: String?
    /// "Week of", before the date.
    var datePrefix: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text(dateText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xxs)
        .background(Theme.Palette.cardBackground, in: RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.tag, style: .continuous)
                .strokeBorder(Color(.separator), lineWidth: 0.5)
        )
    }

    private var dateText: String {
        let formatted = date.formatted(.dateTime.day().month(.abbreviated).year())
        return datePrefix.map { "\($0) \(formatted)" } ?? formatted
    }
}

/// The Audio Graph behind a date-based chart: VoiceOver reads its title
/// and summary, steps through the points and can play each series as tones.
struct DateChartDescriptor: AXChartDescriptorRepresentable {
    struct Point {
        let date: Date
        let value: Double
    }

    struct Series {
        let name: String
        /// Lines are continuous; bars and separate dots are not.
        let isContinuous: Bool
        let points: [Point]
    }

    let title: String
    let summary: String
    /// "Weight", "Minutes", "Heart rate".
    let valueTitle: String
    /// Spoken after each value: "kg", "min", "bpm".
    let valueUnit: String
    var fractionDigits = 0
    let series: [Series]

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = series.flatMap(\.points)
        let unit = valueUnit
        let digits = max(fractionDigits, 0)
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Date",
            range: Self.range(of: points.map { $0.date.timeIntervalSinceReferenceDate }),
            gridlinePositions: []
        ) { seconds in
            Date(timeIntervalSinceReferenceDate: seconds).formatted(date: .abbreviated, time: .omitted)
        }
        let yAxis = AXNumericDataAxisDescriptor(
            title: valueTitle,
            range: Self.range(of: points.map(\.value)),
            gridlinePositions: []
        ) { value in
            "\(value.formatted(.number.precision(.fractionLength(0...digits)))) \(unit)"
        }
        return AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: series.map { item in
                AXDataSeriesDescriptor(
                    name: item.name,
                    isContinuous: item.isContinuous,
                    dataPoints: item.points.map { point in
                        AXDataPoint(x: point.date.timeIntervalSinceReferenceDate, y: point.value)
                    }
                )
            }
        )
    }

    /// Lowest to highest value; `0...1` with nothing to show.
    static func range(of values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return low...high
    }
}

/// Recessive axes: hairline solid gridlines, secondary labels.
struct ProgressChartAxes: ViewModifier {
    func body(content: Content) -> some View {
        content
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    AxisValueLabel()
                }
            }
    }
}

extension View {
    func progressChartAxes() -> some View {
        modifier(ProgressChartAxes())
    }
}

extension Collection where Element: Identifiable, Element.ID == Date {
    /// The element whose date is closest to `date`, for chart selection.
    func nearest(to date: Date?) -> Element? {
        guard let date else { return nil }
        return self.min { abs($0.id.timeIntervalSince(date)) < abs($1.id.timeIntervalSince(date)) }
    }
}
