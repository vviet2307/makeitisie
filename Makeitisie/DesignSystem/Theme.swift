import SwiftUI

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
    }
}
