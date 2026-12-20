import Foundation

/// Spots a broad strength dip that calls for a deload week: the estimated
/// one-rep max falling for several workouts in a row on most lifts. In a
/// calorie deficit this usually means fatigue or too steep a deficit.
public enum StrengthTrend {
    /// One exercise's recent results.
    public struct Series: Equatable, Sendable {
        public var exerciseName: String
        /// Best estimated 1RM of each finished workout with the exercise,
        /// newest first.
        public var bests: [Double]
        /// When the exercise was last trained.
        public var latest: Date

        public init(exerciseName: String, bests: [Double], latest: Date) {
            self.exerciseName = exerciseName
            self.bests = bests
            self.latest = latest
        }
    }

    /// Workouts in a row with a lower estimate than the one before.
    public static let decliningWorkouts = 3
    /// Dips smaller than this share are noise.
    public static let noiseShare = 0.005
    /// Fewer exercises with enough history say nothing about the whole body.
    public static let minimumExercises = 3
    /// Exercises not trained within this many days are left out.
    public static let recentDays = 28

    public static let deloadTitle = "Consider a deload week"
    public static let deloadMessage = "Your estimated max has dropped for 3 workouts in a row on most lifts. "
        + "Train about 10% lighter for a week, same reps. "
        + "Possible causes: fatigue, or a calorie deficit that's too steep."

    /// Each of the last `decliningWorkouts` workouts was lower than the one
    /// before it, beyond noise.
    public static func isDeclining(_ bests: [Double]) -> Bool {
        let recent = Array(bests.prefix(decliningWorkouts + 1))
        guard recent.count == decliningWorkouts + 1,
              recent.allSatisfy({ $0.isFinite && $0 > 0 }) else { return false }
        return zip(recent, recent.dropFirst()).allSatisfy { newer, older in
            newer < older * (1 - noiseShare)
        }
    }

    /// More than half of the recently trained exercises with enough history
    /// are declining, and there are at least `minimumExercises` of them.
    public static func suggestsDeloadWeek(_ series: [Series], now: Date) -> Bool {
        let cutoff = now.addingTimeInterval(-Double(recentDays) * 86_400)
        let eligible = series.filter { $0.latest >= cutoff && $0.bests.count > decliningWorkouts }
        guard eligible.count >= minimumExercises else { return false }
        let declining = eligible.filter { isDeclining($0.bests) }.count
        return declining * 2 > eligible.count
    }
}
