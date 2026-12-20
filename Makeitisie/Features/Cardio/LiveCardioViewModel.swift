import Foundation
import MakeitisieCore
import Observation

/// What the live screen shows at one moment. Everything derives from the
/// start time and the plan, so it never drifts.
struct LiveCardioDisplay: Equatable {
    struct Phase: Equatable {
        let kind: IntervalPhase.Kind
        let round: Int
        let rounds: Int
        /// "0:25"
        let remaining: String
        /// 0…1 through the phase.
        let progress: Double
        /// "Then rest 1:30", "Last round"
        let next: String
    }

    /// "12:34"
    let elapsed: String
    /// The running work or rest; `nil` for steady cardio and once every
    /// round is done.
    let phase: Phase?
    /// Every interval round is done.
    let isIntervalsDone: Bool
}

/// A haptic trigger: the count changes at each interval change; `kind` is
/// the phase that just began (`nil` once the intervals are done).
struct PhaseCue: Equatable {
    var count = 0
    var kind: IntervalPhase.Kind?
}

/// The running session: clock, interval phases, machine settings (saved
/// shortly after the last tap), End and Discard.
@MainActor
@Observable
final class LiveCardioViewModel {
    /// Machine changes are saved once taps pause for this long.
    static let saveDelay: Duration = .milliseconds(600)

    private(set) var session: CardioSession?
    private(set) var type: CardioType = .other
    private(set) var startedAt: Date = .now
    private(set) var schedule: IntervalSchedule?
    private(set) var distanceUnit: DistanceUnit = .km
    private(set) var phaseCue = PhaseCue()
    /// The session was finished or discarded: leave the screen.
    private(set) var isEnded = false
    var errorAlert = ErrorAlert()

    private var currentMachine: CardioMachineSettings = .none
    private var pendingSave: Task<Void, Never>?

    private let cardio: CardioService
    private let coordinator: CardioCoordinator

    init(services: AppServices) {
        self.cardio = services.cardio
        self.coordinator = services.cardioCoordinator
    }

    var title: String { type.displayName }

    /// Steppers write here; the change is saved after a short pause.
    var machine: CardioMachineSettings {
        get { currentMachine }
        set {
            currentMachine = newValue.applicable(to: type)
            scheduleSave()
        }
    }

    func load() {
        do {
            guard let session = try cardio.activeSession() else {
                isEnded = true
                return
            }
            self.session = session
            type = session.type
            startedAt = session.startedAt
            schedule = session.schedule
            currentMachine = session.machineSettings
            distanceUnit = try cardio.distanceUnit()
        } catch {
            errorAlert.show(error)
        }
    }

    func display(at now: Date) -> LiveCardioDisplay {
        let elapsed = DurationFormatting.clock(now.timeIntervalSince(startedAt))
        guard let schedule else {
            return LiveCardioDisplay(elapsed: elapsed, phase: nil, isIntervalsDone: false)
        }
        guard let phase = schedule.phase(at: now) else {
            return LiveCardioDisplay(elapsed: elapsed, phase: nil, isIntervalsDone: schedule.isFinished(at: now))
        }
        let length = phase.end.timeIntervalSince(phase.start)
        let remaining = phase.end.timeIntervalSince(now)
        return LiveCardioDisplay(
            elapsed: elapsed,
            phase: LiveCardioDisplay.Phase(
                kind: phase.kind,
                round: phase.round,
                rounds: schedule.plan.rounds,
                // Rounds up, so a phase shows its full length at its start
                // and never reads 0:00 while running.
                remaining: DurationFormatting.clock(Int(remaining.rounded(.up))),
                progress: length > 0 ? min(max(1 - remaining / length, 0), 1) : 1,
                next: Self.nextLine(after: phase, in: schedule)
            ),
            isIntervalsDone: false
        )
    }

    /// When the next phase (or the end of the intervals) begins.
    func nextPhaseChange(after now: Date) -> Date? {
        guard let schedule else { return nil }
        if let next = schedule.phases(startingAfter: now).first {
            return next.start
        }
        return schedule.endsAt > now ? schedule.endsAt : nil
    }

    /// A phase began: haptic, and the Live Activity follows.
    func phaseDidChange(now: Date = .now) {
        phaseCue = PhaseCue(count: phaseCue.count + 1, kind: schedule?.phase(at: now)?.kind)
        coordinator.refresh(now: now)
    }

    /// Saves pending machine changes now (before finishing or leaving).
    func flushPendingSave() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        saveMachine()
    }

    /// The finish sheet opens with the latest machine settings saved.
    func prepareToFinish() -> CardioSession? {
        flushPendingSave()
        return session
    }

    /// Called once the finish sheet saved or discarded the session.
    func sessionEnded() {
        pendingSave?.cancel()
        pendingSave = nil
        isEnded = true
    }

    func discard() -> Bool {
        guard let session else { return false }
        pendingSave?.cancel()
        pendingSave = nil
        do {
            try cardio.discard(session)
            isEnded = true
            return true
        } catch {
            errorAlert.show(error)
            return false
        }
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.pendingSave = nil
            self?.saveMachine()
        }
    }

    private func saveMachine() {
        guard let session, !session.isFinished, session.machineSettings != currentMachine else { return }
        do {
            try cardio.updateMachineSettings(session, to: currentMachine)
        } catch {
            errorAlert.show(error)
            currentMachine = session.machineSettings
        }
    }

    /// "Then rest 1:30", "Then work 30 s", "Last round"
    private static func nextLine(after phase: IntervalPhase, in schedule: IntervalSchedule) -> String {
        guard let next = schedule.phases(startingAfter: phase.start).first else {
            return "Last round"
        }
        let seconds = Int(next.end.timeIntervalSince(next.start).rounded())
        return "Then \(next.kind.title.lowercased()) \(IntervalPlan.seconds(seconds))"
    }
}
