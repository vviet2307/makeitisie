import Foundation
import MakeitisieCore
import SwiftData

/// A set row. Planned until `completedAt` is set, then a logged set.
///
/// Weight is always stored in kilograms. Rest data (`restBefore`,
/// `restStatus`) is recorded per set so the progression engine can tell
/// rest-caused misses from strength failures.
@Model
final class LoggedSet {
    /// 0-based position within its exercise. Partner rows share the index of
    /// the user's set they alternate with.
    var setIndex: Int = 0
    var weightKg: Double = 0
    var targetReps: Int = 0
    /// `nil` until the set is logged.
    var achievedReps: Int?
    /// Reps in reserve, 0–4. Optional.
    var rir: Int?
    /// Seconds the set took (set timer).
    var setDuration: TimeInterval?
    /// Seconds of actual rest before this set.
    var restBefore: TimeInterval?
    var restStatusRaw: String?
    var performedByRaw: String = Performer.me.rawValue
    var isWarmup: Bool = false
    var completedAt: Date?

    /// The exercise actually performed (can differ from the plan after a swap).
    var exercise: Exercise?
    var sessionExercise: SessionExercise?
    /// Set when a partner set is saved to the partner's own profile.
    var partner: Partner?

    init(
        setIndex: Int,
        weightKg: Double,
        targetReps: Int,
        performedBy: Performer = .me,
        isWarmup: Bool = false
    ) {
        self.setIndex = setIndex
        self.weightKg = weightKg
        self.targetReps = targetReps
        self.performedByRaw = performedBy.rawValue
        self.isWarmup = isWarmup
    }

    var performedBy: Performer {
        get { Performer(rawValue: performedByRaw) ?? .me }
        set { performedByRaw = newValue.rawValue }
    }

    var restStatus: RestStatus? {
        get { restStatusRaw.flatMap(RestStatus.init(rawValue:)) }
        set { restStatusRaw = newValue?.rawValue }
    }

    var isCompleted: Bool { completedAt != nil }

    /// Weight × reps for completed sets, 0 otherwise.
    var volumeKg: Double {
        guard let achievedReps else { return 0 }
        return weightKg * Double(achievedReps)
    }
}
