import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Live Activity content and rest alert")
struct RestActivityTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 2_000_000)
    private let range = RestRange(min: 120, target: 180, max: 240)
    private let locale = Locale(identifier: "en_US_POSIX")
    private let plan = SetPlan(number: 2, count: 3, weightKg: 80, reps: 8)

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    private func resting(extraSeconds: Int = 0, nextSet: SetPlan? = nil) -> WorkoutTimerPhase {
        .resting(RestTimer(startedAt: t0, range: range, extraSeconds: extraSeconds, exerciseName: "Bench Press", nextSet: nextSet))
    }

    // MARK: Set plan

    @Test("Set plan text shows position and load")
    func setPlanText() {
        #expect(plan.position == "Set 2 of 3")
        #expect(plan.description(unit: .kg, locale: locale) == "Set 2 of 3 · 80 kg × 8")
        let unloaded = SetPlan(number: 1, count: 4, weightKg: 0, reps: 12)
        #expect(unloaded.description(unit: .kg, locale: locale) == "Set 1 of 4 · 12 reps")
        let pounds = SetPlan(number: 1, count: 3, weightKg: WeightUnit.lb.toKilograms(135), reps: 5)
        #expect(pounds.description(unit: .lb, locale: locale) == "Set 1 of 3 · 135 lb × 5")
    }

    // MARK: Phase transitions

    @Test("Starting a set keeps what the set is")
    func startingSet() {
        let fromRest = resting(nextSet: plan).startingSet(at: at(150))
        #expect(fromRest == .inSet(SetTimer(startedAt: at(150), exerciseName: "Bench Press", plan: plan)))
        #expect(fromRest.setStartedAt == at(150))
        #expect(fromRest.restTimer == nil)

        let restarted = fromRest.startingSet(at: at(200))
        #expect(restarted.setTimer?.exerciseName == "Bench Press")
        #expect(restarted.setTimer?.plan == plan)
        #expect(restarted.setStartedAt == at(200))

        #expect(WorkoutTimerPhase.idle.startingSet(at: t0) == .inSet(SetTimer(startedAt: t0)))
    }

    @Test("Only a different rest counts as a new rest")
    func newRest() {
        var extended = RestTimer(startedAt: t0, range: range, exerciseName: "Bench Press")
        extended.extend()
        let next = WorkoutTimerPhase.resting(RestTimer(startedAt: at(300), range: range, exerciseName: "Row"))

        #expect(resting().startsNewRest(after: .idle))
        #expect(resting().startsNewRest(after: .inSet(SetTimer(startedAt: t0))))
        #expect(next.startsNewRest(after: resting()))
        #expect(!WorkoutTimerPhase.resting(extended).startsNewRest(after: resting()))
        #expect(!resting(nextSet: plan).startsNewRest(after: resting()))
        #expect(!WorkoutTimerPhase.idle.startsNewRest(after: resting()))
        #expect(!resting().startingSet(at: at(10)).startsNewRest(after: resting()))
    }

    @Test("Rests saved before set plans existed still load")
    func decodesOlderRest() throws {
        let saved = #"{"resting":{"_0":{"startedAt":0,"range":{"min":60,"target":90,"max":120},"extraSeconds":15,"exerciseName":"Curl"}}}"#
        let phase = try JSONDecoder().decode(WorkoutTimerPhase.self, from: Data(saved.utf8))
        let rest = try #require(phase.restTimer)
        #expect(rest.exerciseName == "Curl")
        #expect(rest.extraSeconds == 15)
        #expect(rest.nextSet == nil)
    }

    // MARK: Live Activity content

    @Test("−15 s moves the target down, not below the minimum")
    func shorten() {
        var timer = RestTimer(startedAt: t0, range: range, exerciseName: "Bench Press")
        timer.shorten()
        #expect(timer.extraSeconds == -15)
        #expect(timer.targetEnd == at(165))
        #expect(timer.range == range)

        var short = RestTimer(startedAt: t0, range: RestRange(min: 20, target: 30, max: 60), exerciseName: "Curl")
        #expect(short.canShorten)
        short.shorten()
        #expect(short.targetSeconds == 15)
        #expect(!short.canShorten)
        short.shorten()
        #expect(short.targetSeconds == 15)
    }

    @Test("The range bar marks the green zone and the target")
    func rangeBar() throws {
        let bar = try #require(RestActivityState(phase: resting(), unit: .kg, locale: locale)?.rangeBar)
        #expect(bar.end == at(240))
        #expect(bar.greenStart == 0.5)
        #expect(bar.greenEnd == 1)
        #expect(bar.target == 0.75)

        // +15 s past the maximum stretches the bar to the new target.
        let stretched = WorkoutTimerPhase.resting(
            RestTimer(startedAt: t0, range: range, extraSeconds: 120, exerciseName: "Bench Press")
        )
        let long = try #require(RestActivityState(phase: stretched, unit: .kg, locale: locale)?.rangeBar)
        #expect(long.end == at(300))
        #expect(long.greenStart == 0.4)
        #expect(long.greenEnd == 0.8)
        #expect(long.target == 1)

        let inSet = RestActivityState(phase: resting().startingSet(at: at(10)), unit: .kg, locale: locale)
        #expect(inSet?.rangeBar == nil)
        #expect(inSet?.range == nil)
    }

    @Test("Idle has no Live Activity")
    func idle() {
        #expect(RestActivityState(phase: .idle, unit: .kg, locale: locale) == nil)
    }

    @Test("A rest maps to a countdown that goes stale at the target")
    func restingContent() throws {
        let state = try #require(RestActivityState(phase: resting(nextSet: plan), unit: .kg, locale: locale))
        #expect(state.mode == .resting)
        #expect(state.startedAt == t0)
        #expect(state.targetEnd == at(180))
        #expect(state.countdown == t0...at(180))
        #expect(state.staleDate == at(180))
        #expect(state.exerciseName == "Bench Press")
        #expect(state.setDescription == "Set 2 of 3 · 80 kg × 8")
        #expect(state.canExtend)
        #expect(state.range == range)
        #expect(!state.isPastTarget(at: at(179)))
        #expect(state.isPastTarget(at: at(180)))
    }

    @Test("+15 s moves the countdown end and the stale date")
    func extendedContent() throws {
        let state = try #require(RestActivityState(phase: resting(extraSeconds: 30), unit: .kg, locale: locale))
        #expect(state.targetEnd == at(210))
        #expect(state.staleDate == at(210))
        #expect(state.setDescription == nil)

        let capped = WorkoutTimerPhase.resting(
            RestTimer(startedAt: t0, range: RestRange(min: 600, target: 890, max: 900), exerciseName: "Squat")
        )
        #expect(RestActivityState(phase: capped, unit: .kg, locale: locale)?.canExtend == false)
    }

    @Test("A set in progress counts up and never goes stale")
    func inSetContent() throws {
        let phase = resting(nextSet: plan).startingSet(at: at(100))
        let state = try #require(RestActivityState(phase: phase, unit: .kg, locale: locale))
        #expect(state.mode == .inSet)
        #expect(state.startedAt == at(100))
        #expect(state.countdown == at(100)...at(100))
        #expect(state.staleDate == nil)
        #expect(!state.canExtend)
        #expect(!state.isPastTarget(at: at(1_000)))
        #expect(state.exerciseName == "Bench Press")
        #expect(state.setDescription == "Set 2 of 3 · 80 kg × 8")

        let bare = try #require(RestActivityState(phase: .inSet(SetTimer(startedAt: t0)), unit: .kg, locale: locale))
        #expect(bare.exerciseName == nil)
        #expect(bare.setDescription == nil)
    }

    @Test("The countdown is never inverted")
    func countdownNeverInverted() throws {
        let broken = WorkoutTimerPhase.resting(
            RestTimer(startedAt: t0, range: RestRange(min: 0, target: -30, max: 0), exerciseName: "X")
        )
        let state = try #require(RestActivityState(phase: broken, unit: .kg, locale: locale))
        #expect(state.countdown == t0...t0)
        #expect(state.staleDate == t0)
    }

    @Test("Content state round-trips through JSON")
    func contentCodable() throws {
        let state = try #require(RestActivityState(phase: resting(nextSet: plan), unit: .kg, locale: locale))
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(RestActivityState.self, from: data) == state)
    }

    // MARK: Rest alert

    @Test("Alert fires at the target and names the next set")
    func alert() throws {
        let alert = try #require(RestAlert(phase: resting(nextSet: plan), unit: .kg, locale: locale, now: at(10)))
        #expect(alert.title == "Time for your next set")
        #expect(alert.body == "Bench Press · Set 2 of 3 · 80 kg × 8")
        #expect(alert.fireDate == at(180))
        #expect(alert.delay(from: at(10)) == 170)

        let withoutPlan = try #require(RestAlert(phase: resting(), unit: .kg, locale: locale, now: t0))
        #expect(withoutPlan.body == "Bench Press")
    }

    @Test("No alert outside a rest or once the target has passed")
    func noAlert() {
        #expect(RestAlert(phase: .idle, unit: .kg, now: t0) == nil)
        #expect(RestAlert(phase: .inSet(SetTimer(startedAt: t0)), unit: .kg, now: t0) == nil)
        #expect(RestAlert(phase: resting(), unit: .kg, now: at(180)) == nil)
        #expect(RestAlert(phase: resting(extraSeconds: 15), unit: .kg, now: at(180)) != nil)
    }

    @Test("Alert delay is never zero")
    func minimumDelay() {
        let alert = RestAlert(title: "T", body: "B", fireDate: at(0.2))
        #expect(alert.delay(from: t0) == RestAlert.minimumDelay)
    }
}
