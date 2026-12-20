import Foundation
import MakeitisieCore
import SwiftData

/// A cardio session. Machine settings are optional because not every type
/// uses them (an outdoor walk has no incline setting, a rower has no speed).
@Model
final class CardioSession {
    var typeRaw: String = CardioType.other.rawValue
    var startedAt: Date = Date.now
    var endedAt: Date?
    var distanceKm: Double?
    var avgHeartRate: Int?
    /// Rate of perceived exertion, 1–10. Fallback when heart rate is unknown.
    var rpe: Int?
    var speedKmh: Double?
    var inclinePercent: Double?
    /// Machine level / resistance.
    var level: Int?
    /// MET × body weight × hours. Always labelled as an estimate in the UI.
    var estimatedKcal: Double?
    var notes: String = ""

    @Relationship(deleteRule: .cascade, inverse: \CardioIntervalPlan.session)
    var intervalPlan: CardioIntervalPlan?

    init(type: CardioType, startedAt: Date = .now) {
        self.typeRaw = type.rawValue
        self.startedAt = startedAt
    }

    var type: CardioType {
        get { CardioType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }

    var isFinished: Bool { endedAt != nil }

    func duration(asOf now: Date = .now) -> TimeInterval {
        (endedAt ?? now).timeIntervalSince(startedAt)
    }
}

/// Work/rest interval structure for HIIT sessions.
@Model
final class CardioIntervalPlan {
    var workSeconds: Int = 30
    var restSeconds: Int = 90
    var rounds: Int = 8

    var session: CardioSession?

    init(workSeconds: Int, restSeconds: Int, rounds: Int) {
        self.workSeconds = workSeconds
        self.restSeconds = restSeconds
        self.rounds = rounds
    }

    var totalSeconds: Int {
        (workSeconds + restSeconds) * rounds
    }
}
