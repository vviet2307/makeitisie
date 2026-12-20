import Foundation

/// Clock-style duration strings used by timers and rest ranges.
public enum DurationFormatting {
    /// 75 → "1:15", 3725 → "1:02:05". Negative values are clamped to 0;
    /// callers that need a sign ("−0:15") add it themselves.
    public static func clock(_ totalSeconds: Int) -> String {
        let seconds = Swift.max(0, totalSeconds)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remainder = seconds % 60
        let paddedSeconds = remainder < 10 ? "0\(remainder)" : "\(remainder)"
        if hours > 0 {
            let paddedMinutes = minutes < 10 ? "0\(minutes)" : "\(minutes)"
            return "\(hours):\(paddedMinutes):\(paddedSeconds)"
        }
        return "\(minutes):\(paddedSeconds)"
    }

    /// Rounds down to whole seconds, matching what a running timer displays.
    public static func clock(_ interval: TimeInterval) -> String {
        guard interval.isFinite else { return clock(0) }
        return clock(Int(interval.rounded(.down)))
    }
}
