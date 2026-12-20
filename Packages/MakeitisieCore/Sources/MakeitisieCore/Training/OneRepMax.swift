import Foundation

/// Estimated one-rep max formulas.
public enum OneRepMax {
    /// Epley: weight × (1 + reps / 30). A single rep returns the weight itself.
    /// Returns `nil` when there is no external load or no completed rep.
    public static func epley(weightKg: Double, reps: Int) -> Double? {
        guard weightKg.isFinite, weightKg > 0, reps > 0 else { return nil }
        guard reps > 1 else { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }
}
