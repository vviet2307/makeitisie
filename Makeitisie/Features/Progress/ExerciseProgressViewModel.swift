import Foundation
import MakeitisieCore
import Observation

/// One exercise's progress: a chart per metric, rest stats and history.
@MainActor
@Observable
final class ExerciseProgressViewModel {
    enum Metric: String, CaseIterable, Identifiable {
        case estimatedOneRepMax = "e1RM"
        case topSet = "Top set"
        case volume = "Volume"
        case reps = "Reps"

        var id: Self { self }

        /// Shown above the chart.
        var title: String {
            switch self {
            case .estimatedOneRepMax: "Estimated 1RM per workout"
            case .topSet: "Heaviest set per workout"
            case .volume: "Volume per workout"
            case .reps: "Reps per workout"
            }
        }

        /// Sums are drawn as bars from zero; levels as a line.
        var isTotal: Bool {
            self == .volume || self == .reps
        }
    }

    let exercise: Exercise
    var metric: Metric = .estimatedOneRepMax
    private(set) var progress: ExerciseProgress?
    private(set) var weightUnit: WeightUnit = .kg
    var errorAlert = ErrorAlert()

    private let service: ProgressService
    private let settings: SettingsRepository

    init(exercise: Exercise, services: AppServices) {
        self.exercise = exercise
        self.service = services.progress
        self.settings = services.settings
    }

    func load() {
        do {
            weightUnit = try settings.current().weightUnit
        } catch {
            errorAlert.show(error)
        }
        let progress = service.progress(of: exercise)
        self.progress = progress
        if !metrics(for: progress).contains(metric) {
            metric = metrics(for: progress)[0]
        }
    }

    /// Bodyweight work only has reps to chart.
    var metrics: [Metric] {
        progress.map(metrics(for:)) ?? [.estimatedOneRepMax]
    }

    /// The selected metric in the display unit, oldest first.
    var points: [ExerciseProgress.Point] {
        guard let progress else { return [] }
        switch metric {
        case .estimatedOneRepMax: return converted(progress.estimatedOneRepMax)
        case .topSet: return converted(progress.topSetWeight)
        case .volume: return converted(progress.volume)
        case .reps: return progress.totalReps
        }
    }

    /// "82.5 kg", "3,450 kg", "24 reps" for a value from `points`.
    func valueText(_ value: Double) -> String {
        Self.valueText(value, metric: metric, unit: weightUnit)
    }

    /// `value` is already in `unit` (or a rep count).
    nonisolated static func valueText(_ value: Double, metric: Metric, unit: WeightUnit) -> String {
        switch metric {
        case .estimatedOneRepMax, .topSet:
            "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit.symbol)"
        case .volume:
            "\(value.formatted(.number.precision(.fractionLength(0)))) \(unit.symbol)"
        case .reps:
            "\(Int(value.rounded())) reps"
        }
    }

    /// The axis label for the selected metric.
    var unitLabel: String {
        metric == .reps ? "Reps" : weightUnit.symbol
    }

    private func metrics(for progress: ExerciseProgress) -> [Metric] {
        progress.isUnloaded ? [.reps] : [.estimatedOneRepMax, .topSet, .volume]
    }

    private func converted(_ points: [ExerciseProgress.Point]) -> [ExerciseProgress.Point] {
        points.map { ExerciseProgress.Point(date: $0.date, value: weightUnit.fromKilograms($0.value)) }
    }
}
