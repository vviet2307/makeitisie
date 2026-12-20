import Foundation
import MakeitisieCore
import Observation

/// The start sheet: machine settings and the interval plan, pre-filled from
/// the last session of the type, then Start.
@MainActor
@Observable
final class CardioStartViewModel {
    let type: CardioType
    var machine: CardioMachineSettings = .none
    /// Used only by `.intervals`.
    var intervalPlan: IntervalPlan = .default
    /// Starting would make 3+ interval sessions in 7 days in a deficit.
    private(set) var suggestsZone2 = false
    private(set) var distanceUnit: DistanceUnit = .km
    /// Bumped when the session starts, for a haptic.
    private(set) var startedCount = 0
    var errorAlert = ErrorAlert()

    private let cardio: CardioService

    init(type: CardioType, cardio: CardioService, now: Date = .now) {
        self.type = type
        self.cardio = cardio
        load(now: now)
    }

    var usesIntervals: Bool { type == .intervals }

    var hasMachineSettings: Bool { !type.settings.isEmpty }

    func load(now: Date = .now) {
        do {
            let options = try cardio.startOptions(for: type)
            machine = options.machine
            intervalPlan = options.plan ?? .default
            suggestsZone2 = try cardio.suggestsZone2(beforeStarting: type, now: now)
            distanceUnit = try cardio.distanceUnit()
        } catch {
            errorAlert.show(error)
        }
    }

    /// Returns `false` and shows the error when the session can't start
    /// (another session or a lift workout is running).
    func start(now: Date = .now) -> Bool {
        let options = CardioStartOptions(machine: machine, plan: usesIntervals ? intervalPlan : nil)
        do {
            try cardio.start(type, options: options, now: now)
            startedCount += 1
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }
}
