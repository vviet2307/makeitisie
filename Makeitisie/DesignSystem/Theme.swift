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
        /// Fill behind stepper buttons and other controls placed on cards.
        static let controlBackground = Color(.tertiarySystemFill)

        /// Rest-state colours, used consistently wherever rest is shown.
        static let restInRange = Hue.green
        static let restOver = Hue.orange
        static let restUnder = Hue.red
        static let completed = Hue.green
        /// Duo mode: the partner's rows, turn and buttons.
        static let partner = Hue.purple
        /// Progression hints. "Rest longer" uses `restUnder`.
        static let progressionIncrease = Hue.green
        static let progressionHold = Hue.blue
        static let progressionDecrease = Hue.orange
        /// Personal records in the summary and history.
        static let personalRecord = Hue.yellow
        /// Attendance calendar: trained days and missed planned days.
        static let attendanceWent = Hue.green
        static let attendanceMissed = Hue.red
        /// Nutrition meters: the fill, a cap passed (calories, fat) and the
        /// protein goal reached. State colours always come with an icon or a
        /// label.
        static let macroMeter = chartSeries
        static let macroOver = Hue.orange
        static let macroGoalHit = Hue.green
        /// Interval phases, always shown with the phase's name and icon.
        static let cardioWork = Hue.orange
        static let cardioRest = Hue.green
        /// A change made for this session only ("Swapped").
        static let sessionChange = Hue.orange
        /// Problems shown inline, with a warning icon.
        static let error = Hue.red
        /// The accent behind white text (filled buttons, selected day chips):
        /// deep red #8B0000 in both modes. `Color.accentColor` is the text
        /// and icon accent, which is brighter in dark mode.
        static let accentFill = Color("AccentFill")
        /// Behind white text (the short-rest toast): one deep red that keeps
        /// over 6:1 with white in both modes.
        static let alertFill = Color(UIColor(rgb: 0xC00013))

        /// The one hue a single-series chart wears; dark mode gets its own
        /// lighter step for contrast on the dark surface.
        static let chartSeries = Color.adaptive(light: 0x257DE0, dark: 0x338CED)
        /// De-emphasised marks under a highlighted series (daily weigh-ins
        /// under the 7-day average).
        static let chartMuted = Color(.systemGray)
    }

    /// Status hues. Each is used for text, icons and fills alike, so each
    /// mode gets its own step: light mode is darker than the system colour
    /// and dark mode lighter, which keeps at least 4.5:1 for text on cards,
    /// on the grouped background and on the hue's own 15 % tag fill. The
    /// Live Activities keep their own colours on a fixed dark background.
    enum Hue {
        static let green = Color.adaptive(light: 0x1B7533, dark: 0x30D158)
        static let orange = Color.adaptive(light: 0xB33000, dark: 0xFF9F0A)
        static let red = Color.adaptive(light: 0xC00013, dark: 0xFF6961)
        static let yellow = Color.adaptive(light: 0x9E4700, dark: 0xFFD60A)
        static let purple = Color.adaptive(light: 0x8944AB, dark: 0xC77DFF)
        static let blue = Color.adaptive(light: 0x0040DD, dark: 0x409CFF)
    }

    /// At accessibility text sizes the app switches to its accessibility
    /// layout: side-by-side content stacks, grids drop to one column and
    /// one-line labels may wrap, so nothing is squeezed or cut off.
    enum Layout {
        static func isAccessibilityLayout(_ size: DynamicTypeSize) -> Bool {
            size.isAccessibilitySize
        }

        static func columns(_ regular: Int, for size: DynamicTypeSize) -> Int {
            isAccessibilityLayout(size) ? 1 : max(regular, 1)
        }

        /// `regular` lines normally; as many as needed in the accessibility layout.
        static func lineLimit(_ regular: Int, for size: DynamicTypeSize) -> Int? {
            isAccessibilityLayout(size) ? nil : regular
        }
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

extension Color {
    /// One sRGB colour per appearance, e.g. `.adaptive(light: 0x1B7533, dark: 0x30D158)`.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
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

    /// After a logged set's rest time ("1:10 short"), so the state never
    /// rests on colour alone; nothing when the rest was in range.
    var loggedNote: String? {
        switch self {
        case .under: "short"
        case .inRange: nil
        case .over: "long"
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
