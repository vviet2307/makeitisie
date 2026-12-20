import Foundation

/// The "Why?" sheet: the progression and rest rules in plain language.
public enum ProgressionGuide {
    public struct Section: Identifiable, Equatable, Sendable {
        public var title: String
        public var body: String

        public var id: String { title }
    }

    public static let title = "How suggestions work"

    public static let sections: [Section] = [
        Section(
            title: "Double progression",
            body: "Each exercise has a rep range, such as 8–12. Keep the weight and add reps until every set "
                + "reaches the top of the range with at least one rep in reserve. Then add the smallest jump "
                + "(usually 2.5 kg, or 5 kg on big leg lifts) and start again at the bottom. In a calorie "
                + "deficit, holding your weights is already a win: you're keeping muscle while losing fat."
        ),
        Section(
            title: "Rest is part of the set",
            body: "Each exercise has a rest range based on research: about 2–4 minutes for heavy compound "
                + "lifts, less for isolation work. Shorter rests cost reps. If you miss reps after resting "
                + "less than the minimum, that's a rest problem, not a strength problem: the app tells you to "
                + "rest longer, and the miss never counts toward a weight drop."
        ),
        Section(
            title: "Drops and deload weeks",
            body: "Fall under the bottom of the range after normal rests in two workouts in a row, and the app "
                + "suggests about 10% less weight so you can build back up with good reps. If your estimated "
                + "max drops for three workouts on most lifts, it suggests a lighter deload week: often a sign "
                + "of fatigue or a deficit that's too steep. Suggestions only pre-fill your sets; you can "
                + "always change them."
        ),
    ]
}
