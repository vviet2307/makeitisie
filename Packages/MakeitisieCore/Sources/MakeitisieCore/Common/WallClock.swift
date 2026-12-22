import Foundation

extension Calendar {
    /// The wall-clock time `minute` minutes after midnight on `day`,
    /// following daylight-saving changes. Minutes outside a day are clamped.
    func wallClock(on day: Date, minuteOfDay minute: Int) -> Date? {
        let minute = Swift.min(Swift.max(minute, 0), 24 * 60 - 1)
        var components = dateComponents([.year, .month, .day], from: day)
        components.hour = minute / 60
        components.minute = minute % 60
        return date(from: components)
    }
}
