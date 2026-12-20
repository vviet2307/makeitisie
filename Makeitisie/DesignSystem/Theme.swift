import MakeitisieCore
import SwiftUI
import UIKit

/// Design tokens. Dark-first, high contrast, generous spacing, big targets.
enum Theme {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 20
        static let control: CGFloat = 14
        static let tag: CGFloat = 8
    }

    enum Size {
        /// Apple's minimum tap target.
        static let minimumTapTarget: CGFloat = 44
        /// Target for primary gym actions (set logging, start/stop).
        static let primaryTapTarget: CGFloat = 56
    }

    enum Palette {
        static let cardBackground = Color(.secondarySystemGroupedBackground)
        static let screenBackground = Color(.systemGroupedBackground)
        /// Rest-state colours, used consistently wherever rest is shown.
        static let restInRange = Color.green
        static let restOver = Color.orange
        static let restUnder = Color.red
        /// Fill behind stepper buttons and other controls placed on cards.
        static let controlBackground = Color(.tertiarySystemFill)
        static let completed = Color.green
        /// Duo mode: the partner's rows, turn and buttons.
        static let partner = Color.purple
        /// Progression hints. "Rest longer" uses `restUnder`.
        static let progressionIncrease = Color.green
        static let progressionHold = Color.blue
        static let progressionDecrease = Color.orange
        /// Personal records in the summary and history.
        static let personalRecord = Color.yellow
        /// Attendance calendar: trained days and missed planned days.
        static let attendanceWent = Color.green
        static let attendanceMissed = Color.red
        /// The one hue a single-series chart wears; dark mode gets its own
        /// lighter step for contrast on the dark surface.
        static let chartSeries = Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: 0x338CED) : UIColor(rgb: 0x257DE0)
        })
        /// De-emphasised marks under a highlighted series (daily weigh-ins
        /// under the 7-day average).
        static let chartMuted = Color(.systemGray)
        /// Nutrition meters: the fill, a cap passed (calories, fat) and the
        /// protein goal reached. State colours always come with an icon or a
        /// label.
        static let macroMeter = chartSeries
        static let macroOver = Color.orange
        static let macroGoalHit = Color.green
        /// Interval phases, always shown with the phase's name and icon.
        static let cardioWork = Color.orange
        static let cardioRest = Color.green
    }

    enum Chart {
        static let height: CGFloat = 220
        static let lineWidth: CGFloat = 2
        /// About 8 pt across.
        static let pointSize: CGFloat = 50
        static let barWidth: CGFloat = 12
        static let barCornerRadius: CGFloat = 4
    }
}

private extension UIColor {
    /// `0x257DE0` → opaque sRGB colour.
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension RestStatus {
    /// Red before the minimum, green in range, orange past the maximum.
    var color: Color {
        switch self {
        case .under: Theme.Palette.restUnder
        case .inRange: Theme.Palette.restInRange
        case .over: Theme.Palette.restOver
        }
    }

    /// Shown on the rest timer.
    var timerLabel: String {
        switch self {
        case .under: "Recovering"
        case .inRange: "Good to go"
        case .over: "Long rest"
        }
    }
}
