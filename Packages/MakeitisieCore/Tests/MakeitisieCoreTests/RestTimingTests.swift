import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Rest measurement and timer")
struct RestTimingTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let range = RestRange(min: 120, target: 180, max: 240)

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    // MARK: Measurement

    @Test("First set of a session has no rest")
    func firstSet() {
        let result = RestMeasurement.measure(completedAt: at(60), reps: 10, setStartedAt: nil, previousCompletedAt: nil)
        #expect(result == .init(restBefore: nil, setDuration: nil))
    }

    @Test("Measured start gives exact rest and set duration")
    func measuredStart() {
        let result = RestMeasurement.measure(
            completedAt: at(200), reps: 8, setStartedAt: at(170), previousCompletedAt: at(0)
        )
        #expect(result == .init(restBefore: 170, setDuration: 30))
    }

    @Test("Without a start tap the set length is estimated from reps")
    func estimatedStart() {
        // 10 reps × 4 s = 40 s set → rest = 220 − 40.
        let result = RestMeasurement.measure(
            completedAt: at(220), reps: 10, setStartedAt: nil, previousCompletedAt: at(0)
        )
        #expect(result == .init(restBefore: 180, setDuration: nil))
    }

    @Test("Estimated set length is bounded")
    func estimateBounds() {
        #expect(RestMeasurement.estimatedSetDuration(reps: 1) == 15)
        #expect(RestMeasurement.estimatedSetDuration(reps: 10) == 40)
        #expect(RestMeasurement.estimatedSetDuration(reps: 50) == 90)
        #expect(RestMeasurement.estimatedSetDuration(reps: -3) == 15)
    }

    @Test("Back-to-back logging and long breaks are not recorded as rest")
    func untrackable() {
        let quick = RestMeasurement.measure(completedAt: at(25), reps: 5, setStartedAt: nil, previousCompletedAt: at(0))
        #expect(quick.restBefore == nil)
        let long = RestMeasurement.measure(completedAt: at(2_000), reps: 5, setStartedAt: nil, previousCompletedAt: at(0))
        #expect(long.restBefore == nil)
    }

    @Test("Invalid start taps fall back to the estimate")
    func invalidStart() {
        // Start before the previous set ended.
        let early = RestMeasurement.measure(
            completedAt: at(300), reps: 10, setStartedAt: at(-10), previousCompletedAt: at(0)
        )
        #expect(early == .init(restBefore: 260, setDuration: nil))
        // Start after completion.
        let late = RestMeasurement.measure(
            completedAt: at(300), reps: 10, setStartedAt: at(400), previousCompletedAt: at(0)
        )
        #expect(late == .init(restBefore: 260, setDuration: nil))
        // "Start set" tapped and forgotten for 20 minutes.
        let forgotten = RestMeasurement.measure(
            completedAt: at(1_500), reps: 10, setStartedAt: at(300), previousCompletedAt: at(200)
        )
        #expect(forgotten.setDuration == nil)
    }

    // MARK: Timer

    @Test("Countdown, overtime and colour states come from dates")
    func timerStates() {
        let timer = RestTimer(startedAt: t0, range: range, exerciseName: "Bench")
        #expect(timer.remaining(at: at(60)) == 120)
        #expect(timer.status(at: at(60)) == .under)
        #expect(timer.status(at: at(150)) == .inRange)
        #expect(!timer.isPastTarget(at: at(179)))
        #expect(timer.isPastTarget(at: at(180)))
        #expect(timer.remaining(at: at(200)) == -20)
        #expect(timer.status(at: at(250)) == .over)
        #expect(timer.elapsed(at: at(-5)) == 0)
    }

    @Test("+15 s moves the target but not the range, and is capped")
    func extend() {
        var timer = RestTimer(startedAt: t0, range: range, exerciseName: "Bench")
        timer.extend()
        #expect(timer.targetSeconds == 195)
        #expect(timer.targetEnd == at(195))
        #expect(timer.status(at: at(250)) == .over)

        var capped = RestTimer(startedAt: t0, range: RestRange(min: 600, target: 890, max: 900), exerciseName: "X")
        #expect(!capped.canExtend)
        capped.extend()
        #expect(capped.targetSeconds == 890)
    }

    @Test("Timer phase round-trips through JSON")
    func phaseCodable() throws {
        let phases: [WorkoutTimerPhase] = [
            .idle,
            .resting(RestTimer(startedAt: t0, range: range, extraSeconds: 15, exerciseName: "Squat")),
            .inSet(SetTimer(startedAt: t0)),
            .inSet(SetTimer(startedAt: t0, exerciseName: "Squat", plan: SetPlan(number: 2, count: 3, weightKg: 100, reps: 5))),
        ]
        for phase in phases {
            let data = try JSONEncoder().encode(phase)
            #expect(try JSONDecoder().decode(WorkoutTimerPhase.self, from: data) == phase)
        }
        #expect(phases[1].restTimer?.exerciseName == "Squat")
        #expect(phases[2].setStartedAt == t0)
        #expect(phases[0].restTimer == nil)
    }

    @Test("Countdown clock text", arguments: [
        (83.4, "1:24"),
        (0.2, "0:01"),
        (0, "0:00"),
        (-12.7, "+0:12"),
        (-75, "+1:15"),
    ])
    func countdownClock(interval: TimeInterval, expected: String) {
        #expect(interval.countdownClock == expected)
    }
}
