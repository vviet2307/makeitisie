import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Duo timer, alerts and Live Activity")
struct DuoTimerTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 4_000_000)
    /// 2:00–4:00, target 3:00.
    private let range = RestRange(min: 120, target: 180, max: 240)
    private let locale = Locale(identifier: "en_US_POSIX")

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    private func rest(extraSeconds: Int = 0) -> RestTimer {
        RestTimer(
            startedAt: t0,
            range: range,
            extraSeconds: extraSeconds,
            exerciseName: "Squat",
            nextSet: SetPlan(number: 2, count: 3, weightKg: 100, reps: 5)
        )
    }

    private var duo: WorkoutTimerState {
        WorkoutTimerState(phase: .idle, partner: PartnerClock(name: "Alex"))
    }

    // MARK: Turns

    @Test("The turn is the partner's only while their set is timed")
    func turn() {
        #expect(WorkoutTimerState.idle.turn == .me)
        #expect(duo.turn == .me)
        #expect(duo.swappingTurn(at: t0).turn == .partner)
        #expect(!PartnerClock(name: "Alex").isLifting)
    }

    @Test("Logging my set starts my rest and the partner's set at the same moment")
    func loggingMySet() {
        let after = duo.afterLoggingMySet(at: t0, rest: rest())
        #expect(after.phase == .resting(rest()))
        #expect(after.partner == PartnerClock(name: "Alex", setStartedAt: t0))
        #expect(after.turn == .partner)

        let solo = WorkoutTimerState.idle.afterLoggingMySet(at: t0, rest: rest())
        #expect(solo.partner == nil)
        #expect(solo.turn == .me)

        let lastSet = duo.afterLoggingMySet(at: t0, rest: nil)
        #expect(lastSet.phase == .idle)
        #expect(lastSet.turn == .partner)
    }

    @Test("Logging the partner's set hands the turn back; my rest keeps counting")
    func loggingPartnerSet() {
        let after = duo.afterLoggingMySet(at: t0, rest: rest()).afterLoggingPartnerSet()
        #expect(after.turn == .me)
        #expect(after.phase == .resting(rest()))
        #expect(after.partner?.name == "Alex")
    }

    @Test("Starting my set ends a partner set still being timed")
    func startingMySet() {
        let after = duo.afterLoggingMySet(at: t0, rest: rest()).startingMySet(at: at(150))
        #expect(after.turn == .me)
        #expect(after.phase.setStartedAt == at(150))
        #expect(after.phase.setTimer?.exerciseName == "Squat")
    }

    @Test("The swap button toggles the turn; alone it does nothing")
    func swapping() {
        let partnerTurn = duo.swappingTurn(at: at(5))
        #expect(partnerTurn.partner?.setStartedAt == at(5))
        #expect(partnerTurn.swappingTurn(at: at(9)).turn == .me)
        #expect(WorkoutTimerState.idle.swappingTurn(at: t0) == .idle)
    }

    @Test("Turning Duo on and off keeps the user's timer")
    func togglingDuo() {
        let solo = WorkoutTimerState(phase: .resting(rest()))
        let on = solo.with(partnerNamed: "Alex")
        #expect(on.partner == PartnerClock(name: "Alex"))
        #expect(on.phase == solo.phase)
        #expect(on.with(partnerNamed: nil) == solo)

        let lifting = on.swappingTurn(at: t0).with(partnerNamed: "Sam")
        #expect(lifting.partner == PartnerClock(name: "Sam", setStartedAt: t0))
        #expect(on.with(phase: .idle).partner?.name == "Alex")
    }

    @Test("The state survives a relaunch and spots new rests")
    func codable() throws {
        let state = duo.afterLoggingMySet(at: t0, rest: rest())
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(WorkoutTimerState.self, from: data) == state)

        #expect(state.startsNewRest(after: duo))
        #expect(!state.afterLoggingPartnerSet().startsNewRest(after: state))
    }

    // MARK: Alerts

    @Test("Alone: an alert at the target and a gentle nudge at the maximum")
    func soloAlerts() throws {
        let state = WorkoutTimerState(phase: .resting(rest()))
        let alerts = RestAlert.alerts(for: state, unit: .kg, locale: locale, now: t0)
        #expect(alerts.map(\.kind) == [.target, .longRest])
        let long = try #require(alerts.last)
        #expect(long.title == "Rest is long")
        #expect(long.body == "Start your next set: Squat · Set 2 of 3 · 100 kg × 5")
        #expect(long.fireDate == at(240))

        #expect(RestAlert.Kind.target.identifier == "rest-timer.target")
        #expect(RestAlert.Kind.longRest.identifier == "rest-timer.longRest")
        #expect(RestAlert.Kind.partnerOverdue.identifier == "rest-timer.partnerOverdue")
    }

    @Test("No nudge once the countdown reaches the maximum, or once it has passed")
    func noNudge() {
        let extended = WorkoutTimerState(phase: .resting(rest(extraSeconds: 60)))
        #expect(RestAlert.alerts(for: extended, unit: .kg, locale: locale, now: t0).map(\.kind) == [.target])

        let state = WorkoutTimerState(phase: .resting(rest()))
        #expect(RestAlert.alerts(for: state, unit: .kg, locale: locale, now: at(200)).map(\.kind) == [.longRest])
        #expect(RestAlert.alerts(for: state, unit: .kg, locale: locale, now: at(240)).isEmpty)
        #expect(RestAlert.alerts(for: .idle, unit: .kg, locale: locale, now: t0).isEmpty)
        #expect(RestAlert.alerts(for: duo, unit: .kg, locale: locale, now: t0).isEmpty)
    }

    @Test("Duo: the nudge goes to the partner while they are still lifting")
    func partnerNudge() throws {
        let lifting = duo.afterLoggingMySet(at: t0, rest: rest())
        let nudge = try #require(RestAlert.alerts(for: lifting, unit: .kg, locale: locale, now: t0).last)
        #expect(nudge.kind == .partnerOverdue)
        #expect(nudge.title == "Alex, time to wrap up")
        #expect(nudge.body == "Your rest passed 4:00. Next: Squat")

        let back = lifting.afterLoggingPartnerSet()
        #expect(RestAlert.alerts(for: back, unit: .kg, locale: locale, now: t0).last?.kind == .longRest)
    }

    // MARK: Live Activity

    @Test("Live Activity content names whose turn it is")
    func activityContent() throws {
        let lifting = try #require(RestActivityState(
            state: duo.afterLoggingMySet(at: t0, rest: rest()),
            unit: .kg,
            locale: locale
        ))
        #expect(lifting.isDuo)
        #expect(lifting.turn == .partner)
        #expect(lifting.turnTitle == "Alex's turn")
        #expect(lifting.partnerSetTitle == "Alex's set")
        #expect(lifting.partnerSetStartedAt == t0)
        #expect(lifting.targetClock == "3:00")

        let myTurn = try #require(RestActivityState(
            state: duo.afterLoggingMySet(at: t0, rest: rest()).afterLoggingPartnerSet(),
            unit: .kg,
            locale: locale
        ))
        #expect(myTurn.turn == .me)
        #expect(myTurn.turnTitle == "Your turn")
        #expect(myTurn.partnerSetTitle == nil)

        let solo = try #require(RestActivityState(state: WorkoutTimerState(phase: .resting(rest())), unit: .kg, locale: locale))
        #expect(!solo.isDuo)
        #expect(solo.turn == nil)
        #expect(solo.turnTitle == nil)

        #expect(RestActivityState(state: duo, unit: .kg) == nil)
        let orphan = RestActivityState(
            mode: .resting, startedAt: t0, targetEnd: at(180), exerciseName: nil, setDescription: nil,
            canExtend: true, range: range, partnerName: nil, partnerSetStartedAt: t0
        )
        #expect(orphan.partnerSetStartedAt == nil)
    }

    @Test("Content saved before Duo mode still decodes")
    func olderContentDecodes() throws {
        let state = try #require(RestActivityState(phase: .resting(rest()), unit: .kg, locale: locale))
        let data = try JSONEncoder().encode(state)
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "partnerName")
        object.removeValue(forKey: "partnerSetStartedAt")
        let older = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(RestActivityState.self, from: older)
        #expect(decoded == state)
        #expect(decoded.partnerName == nil)
    }
}
