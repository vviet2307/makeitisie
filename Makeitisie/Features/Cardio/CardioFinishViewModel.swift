import Foundation
import MakeitisieCore
import Observation

/// Finishing a session, or logging one that wasn't timed in the app.
/// Everything beyond the duration is optional; the calorie estimate updates
/// as details are added.
@MainActor
@Observable
final class CardioFinishViewModel {
    enum Mode {
        /// Ends the running session.
        case finish(CardioSession)
        /// Records a session from the past.
        case past
    }

    static let defaultPastMinutes = 30

    let mode: Mode
    private var selectedType: CardioType
    /// Past sessions only.
    var startedAt: Date
    /// The latest start a past session may have.
    let latestStart: Date
    private(set) var details: CardioDetails
    private(set) var energy: CardioEnergyContext?
    private(set) var distanceUnit: DistanceUnit = .km
    private(set) var weightUnit: WeightUnit = .kg
    /// Bumped when the session is saved, for a haptic.
    private(set) var savedCount = 0
    var errorAlert = ErrorAlert()

    private let cardio: CardioService
    private let settings: SettingsRepository

    init(mode: Mode, cardio: CardioService, settings: SettingsRepository, now: Date = .now) {
        self.mode = mode
        self.cardio = cardio
        self.settings = settings
        self.latestStart = now
        switch mode {
        case let .finish(session):
            selectedType = session.type
            startedAt = session.startedAt
            details = cardio.finishDetails(for: session, now: now)
        case .past:
            let seconds = Self.defaultPastMinutes * 60
            selectedType = .inclineWalk
            startedAt = now.addingTimeInterval(-TimeInterval(seconds))
            details = CardioDetails(durationSeconds: seconds)
        }
        load()
    }

    var isPast: Bool {
        if case .past = mode { true } else { false }
    }

    var title: String { isPast ? "Log a past session" : "Finish \(type.displayName)" }

    func load() {
        do {
            energy = try cardio.energyContext()
            distanceUnit = try cardio.distanceUnit()
            weightUnit = try settings.current().weightUnit
            if isPast {
                applyLastSettings(for: type)
            }
        } catch {
            errorAlert.show(error)
        }
    }

    // MARK: - Type

    /// Only a past session's type can change; switching pre-fills the new
    /// type's last machine settings.
    var type: CardioType {
        get { selectedType }
        set {
            guard isPast, newValue != selectedType else { return }
            selectedType = newValue
            if !newValue.tracksDistance {
                details.distanceKm = nil
            }
            applyLastSettings(for: newValue)
        }
    }

    // MARK: - Duration

    var durationText: String { CardioFormat.duration(details.durationSeconds) }

    func canStepDuration(byMinutes minutes: Int) -> Bool {
        CardioStepping.duration(details.durationSeconds, byMinutes: minutes) != details.durationSeconds
    }

    func stepDuration(byMinutes minutes: Int) {
        details.durationSeconds = CardioStepping.duration(details.durationSeconds, byMinutes: minutes)
    }

    // MARK: - Distance

    var showsDistance: Bool { type.tracksDistance || details.distanceKm != nil }

    var distanceText: String? {
        details.distanceKm.map { CardioFormat.distanceNumber(km: $0, unit: distanceUnit) }
    }

    func addDistance() {
        details.distanceKm = CardioStepping.startingDistance(
            speedKmh: details.speedKmh,
            durationSeconds: details.durationSeconds,
            unit: distanceUnit
        )
    }

    func removeDistance() {
        details.distanceKm = nil
    }

    func canStepDistance(by steps: Int) -> Bool {
        guard let distance = details.distanceKm else { return false }
        return CardioStepping.distance(distance, by: steps, unit: distanceUnit) != distance
    }

    func stepDistance(by steps: Int) {
        details.distanceKm = details.distanceKm.map { CardioStepping.distance($0, by: steps, unit: distanceUnit) }
    }

    // MARK: - Heart rate

    var heartRateText: String? { details.avgHeartRate.map { "\($0)" } }

    /// "Zone 2 · Easy, can hold a conversation", or "bpm" without a known
    /// maximum heart rate.
    var heartRateCaption: String {
        guard let bpm = details.avgHeartRate,
              let zone = CardioFormat.zoneCaption(bpm: bpm, maxHeartRate: energy?.maxHeartRate) else {
            return "bpm"
        }
        return "bpm · \(zone)"
    }

    func addHeartRate() {
        details.avgHeartRate = CardioRules.defaultHeartRate
    }

    func removeHeartRate() {
        details.avgHeartRate = nil
    }

    func canStepHeartRate(by steps: Int) -> Bool {
        guard let bpm = details.avgHeartRate else { return false }
        return CardioStepping.heartRate(bpm, by: steps) != bpm
    }

    func stepHeartRate(by steps: Int) {
        details.avgHeartRate = details.avgHeartRate.map { CardioStepping.heartRate($0, by: steps) }
    }

    // MARK: - RPE

    var rpeText: String? { details.rpe.map { "\($0)" } }

    var rpeCaption: String? { details.rpe.map { "of 10 · \(CardioFormat.rpeCaption($0))" } }

    func addRPE() {
        details.rpe = CardioStepping.defaultRPE
    }

    func removeRPE() {
        details.rpe = nil
    }

    func canStepRPE(by steps: Int) -> Bool {
        guard let rpe = details.rpe else { return false }
        return CardioStepping.rpe(rpe, by: steps) != rpe
    }

    func stepRPE(by steps: Int) {
        details.rpe = details.rpe.map { CardioStepping.rpe($0, by: steps) }
    }

    // MARK: - Machine

    var machine: CardioMachineSettings {
        get {
            CardioMachineSettings(speedKmh: details.speedKmh, inclinePercent: details.inclinePercent, level: details.level)
        }
        set {
            let applicable = newValue.applicable(to: type)
            details.speedKmh = applicable.speedKmh
            details.inclinePercent = applicable.inclinePercent
            details.level = applicable.level
        }
    }

    // MARK: - Estimate

    var estimate: CardioEnergyEstimate? {
        energy?.estimate(type: type, details: details)
    }

    var methodNote: String? {
        estimate.map { CardioFormat.method($0.method) }
    }

    var weightNote: String? {
        energy.map { CardioFormat.weightNote($0, unit: weightUnit) }
    }

    /// Why Save is disabled, if it is.
    var validationMessage: String? {
        if isPast, startedAt > latestStart {
            return CardioServiceError.futureSession.errorDescription
        }
        return details.validationError?.message
    }

    // MARK: - Saving

    /// Saves the session. Returns `false` and shows the error on failure.
    func save() -> Bool {
        do {
            switch mode {
            case let .finish(session):
                try cardio.finish(session, details: details)
            case .past:
                try cardio.logPast(type, startedAt: startedAt, details: details, now: max(latestStart, .now))
            }
            savedCount += 1
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    /// Deletes the running session. Finish mode only.
    func discard() -> Bool {
        guard case let .finish(session) = mode else { return false }
        do {
            try cardio.discard(session)
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    private func applyLastSettings(for type: CardioType) {
        do {
            machine = try cardio.startOptions(for: type).machine
        } catch {
            errorAlert.show(error)
        }
    }
}
