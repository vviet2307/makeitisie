import Foundation

/// Work and rest lengths and the number of rounds for an interval session.
public struct IntervalPlan: Equatable, Codable, Sendable {
    public static let workRange = 5...600
    /// 0 for back-to-back work.
    public static let restRange = 0...600
    public static let roundsRange = 1...30
    public static let secondsStep = 5
    public static let `default` = IntervalPlan(workSeconds: 30, restSeconds: 90, rounds: 8)

    public var workSeconds: Int
    public var restSeconds: Int
    public var rounds: Int

    public init(workSeconds: Int, restSeconds: Int, rounds: Int) {
        self.workSeconds = workSeconds
        self.restSeconds = restSeconds
        self.rounds = rounds
    }

    public var isValid: Bool {
        Self.workRange.contains(workSeconds) && Self.restRange.contains(restSeconds) && Self.roundsRange.contains(rounds)
    }

    /// Every round's work and rest, the last rest included.
    public var totalSeconds: Int {
        (workSeconds + restSeconds) * rounds
    }

    /// "30 s / 90 s × 8"
    public var summary: String {
        "\(Self.seconds(workSeconds)) / \(Self.seconds(restSeconds)) × \(rounds)"
    }

    /// "30 s", "1:30"
    public static func seconds(_ value: Int) -> String {
        value < 60 ? "\(value) s" : DurationFormatting.clock(value)
    }
}

/// One work or rest stretch of an interval session.
public struct IntervalPhase: Equatable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case work
        case rest

        public var title: String {
            switch self {
            case .work: "Work"
            case .rest: "Rest"
            }
        }
    }

    public var kind: Kind
    /// 1-based.
    public var round: Int
    public var start: Date
    public var end: Date
}

/// Where an interval session is at any moment. Everything derives from the
/// start time and the plan, so it never drifts and survives the app being
/// suspended.
public struct IntervalSchedule: Equatable, Sendable {
    public let plan: IntervalPlan
    public let startedAt: Date
    /// Work and rest in order; zero-length rests are left out.
    public let phases: [IntervalPhase]

    public init(plan: IntervalPlan, startedAt: Date) {
        self.plan = plan
        self.startedAt = startedAt
        var phases: [IntervalPhase] = []
        var cursor = startedAt
        for round in 1...Swift.max(1, plan.rounds) {
            let workEnd = cursor.addingTimeInterval(TimeInterval(Swift.max(0, plan.workSeconds)))
            phases.append(IntervalPhase(kind: .work, round: round, start: cursor, end: workEnd))
            cursor = workEnd
            if plan.restSeconds > 0 {
                let restEnd = cursor.addingTimeInterval(TimeInterval(plan.restSeconds))
                phases.append(IntervalPhase(kind: .rest, round: round, start: cursor, end: restEnd))
                cursor = restEnd
            }
        }
        self.phases = phases
    }

    public var endsAt: Date {
        phases.last?.end ?? startedAt
    }

    /// The phase running at `date`; `nil` before the start and once every
    /// round is done.
    public func phase(at date: Date) -> IntervalPhase? {
        phases.first { $0.start <= date && date < $0.end }
    }

    public func isFinished(at date: Date) -> Bool {
        date >= endsAt
    }

    /// Phases that begin after `date`, for cues.
    public func phases(startingAfter date: Date) -> [IntervalPhase] {
        phases.filter { $0.start > date }
    }
}

/// A cue at an interval change: a notification while the phone is locked.
public struct IntervalCue: Equatable, Sendable {
    public static let identifierPrefix = "cardio-cue."
    /// iOS keeps at most 64 pending notifications per app; this leaves room
    /// for the rest and protein alerts. Later cues follow when the app opens.
    public static let maximumPending = 48

    public var fireDate: Date
    public var title: String
    public var body: String
    /// Unique per change: "cardio-cue.5".
    public var identifier: String

    /// "Work · round 3 of 8" for each change after `now`, then "Intervals
    /// done", nearest first and at most `limit`.
    public static func cues(for schedule: IntervalSchedule, after now: Date, limit: Int = maximumPending) -> [IntervalCue] {
        var cues: [IntervalCue] = []
        for (index, phase) in schedule.phases.enumerated() where phase.start > now {
            let seconds = Int(phase.end.timeIntervalSince(phase.start).rounded())
            let title = "\(phase.kind.title) · round \(phase.round) of \(schedule.plan.rounds)"
            let body = switch phase.kind {
            case .work: "Go hard for \(IntervalPlan.seconds(seconds))."
            case .rest: "Easy for \(IntervalPlan.seconds(seconds))."
            }
            cues.append(IntervalCue(fireDate: phase.start, title: title, body: body, identifier: "\(identifierPrefix)\(index)"))
        }
        if schedule.endsAt > now {
            cues.append(IntervalCue(
                fireDate: schedule.endsAt,
                title: "Intervals done",
                body: "Cool down, then end the session in Makeitisie.",
                identifier: "\(identifierPrefix)done"
            ))
        }
        return Array(cues.prefix(Swift.max(0, limit)))
    }

    /// Every identifier a schedule can use, for clearing.
    public static func allIdentifiers(maximumRounds: Int = IntervalPlan.roundsRange.upperBound) -> [String] {
        (0..<(maximumRounds * 2)).map { "\(identifierPrefix)\($0)" } + ["\(identifierPrefix)done"]
    }
}

/// What the cardio Live Activity shows. The elapsed clock and the phase
/// countdown are drawn from dates, so they tick without updates; the phase
/// itself only changes when the app updates it, so it goes stale at the
/// phase's end and the widget falls back to the elapsed time.
public struct CardioActivityState: Codable, Hashable, Sendable {
    public struct Phase: Codable, Hashable, Sendable {
        public var kind: IntervalPhase.Kind
        public var round: Int
        public var rounds: Int
        public var start: Date
        public var end: Date

        public init(kind: IntervalPhase.Kind, round: Int, rounds: Int, start: Date, end: Date) {
            self.kind = kind
            self.round = round
            self.rounds = rounds
            self.start = start
            self.end = end
        }

        /// "Work · 3/8"
        public var title: String { "\(kind.title) · \(round)/\(rounds)" }
    }

    public var typeName: String
    public var symbol: String
    public var startedAt: Date
    /// The interval phase as of the last update; `nil` for steady cardio
    /// and once intervals are done.
    public var phase: Phase?

    public init(typeName: String, symbol: String, startedAt: Date, phase: Phase?) {
        self.typeName = typeName
        self.symbol = symbol
        self.startedAt = startedAt
        self.phase = phase
    }

    public static func make(type: CardioType, startedAt: Date, schedule: IntervalSchedule?, now: Date) -> CardioActivityState {
        let phase = schedule.flatMap { schedule in
            schedule.phase(at: now).map { current in
                Phase(kind: current.kind, round: current.round, rounds: schedule.plan.rounds, start: current.start, end: current.end)
            }
        }
        return CardioActivityState(typeName: type.displayName, symbol: type.symbol, startedAt: startedAt, phase: phase)
    }

    /// When the phase shown runs out; `nil` when nothing goes stale.
    public var staleDate: Date? { phase?.end }
}
