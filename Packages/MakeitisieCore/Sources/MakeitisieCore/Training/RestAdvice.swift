import Foundation

/// The line under the rest countdown: what the rest means right now.
///
/// Advice only. Nothing here ever blocks starting a set.
public enum RestAdvice: Equatable, Sendable {
    /// Under the range minimum; the countdown says it all.
    case recovering
    /// Inside the range.
    case goodToGo
    /// Past the range maximum.
    case restIsLong
    /// Duo: the partner finished before the user's minimum rest.
    case waitMore(seconds: Int)
    /// Duo: the partner is lifting and the user's rest is not long yet.
    case partnerLifting(name: String)
    /// Duo: the partner is still lifting past the user's maximum rest.
    case nudgePartner(name: String)

    public init(rest: RestTimer, partner: PartnerClock?, at date: Date) {
        let status = rest.status(at: date)
        if let partner {
            if partner.isLifting {
                self = status == .over ? .nudgePartner(name: partner.name) : .partnerLifting(name: partner.name)
                return
            }
            if status == .under {
                let remaining = TimeInterval(rest.range.min) - rest.elapsed(at: date)
                self = .waitMore(seconds: Swift.max(1, Int(remaining.rounded(.up))))
                return
            }
        }
        switch status {
        case .under: self = .recovering
        case .inRange: self = .goodToGo
        case .over: self = .restIsLong
        }
    }

    /// `nil` while recovering alone.
    public var message: String? {
        switch self {
        case .recovering:
            nil
        case .goodToGo:
            "Good to go"
        case .restIsLong:
            "Rest is long, start your next set"
        case let .waitMore(seconds):
            "Wait \(DurationFormatting.clock(seconds)) more"
        case let .partnerLifting(name):
            "\(name) is lifting"
        case let .nudgePartner(name):
            "\(name), time to wrap up your set"
        }
    }
}

extension RestTimer {
    /// Shown when a compound set starts before the range minimum.
    public static let shortRestMessage = "Short rest, expect fewer reps"

    /// Whether starting a set now deserves the short-rest warning: only on
    /// compound lifts, where a short rest costs reps. Never a block.
    public func warnsOfShortRest(at date: Date, isCompound: Bool) -> Bool {
        isCompound && status(at: date) == .under
    }
}
