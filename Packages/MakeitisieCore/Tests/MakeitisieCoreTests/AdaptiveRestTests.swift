import Foundation
import Testing
@testable import MakeitisieCore

@Suite("Adaptive rest")
struct AdaptiveRestTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 3_000_000)
    /// 2:00–4:00, target 3:00.
    private let range = RestRange(min: 120, target: 180, max: 240)

    private func at(_ seconds: TimeInterval) -> Date {
        t0.addingTimeInterval(seconds)
    }

    private var rest: RestTimer {
        RestTimer(startedAt: t0, range: range, exerciseName: "Squat")
    }

    // MARK: Advice under the countdown

    @Test("Alone: recovering, good to go, then a nudge past the maximum")
    func soloAdvice() {
        #expect(RestAdvice(rest: rest, partner: nil, at: at(60)) == .recovering)
        #expect(RestAdvice.recovering.message == nil)
        #expect(RestAdvice(rest: rest, partner: nil, at: at(120)) == .goodToGo)
        #expect(RestAdvice(rest: rest, partner: nil, at: at(240)).message == "Good to go")
        #expect(RestAdvice(rest: rest, partner: nil, at: at(241)) == .restIsLong)
        #expect(RestAdvice.restIsLong.message == "Rest is long, start your next set")
    }

    @Test("Duo: wait when the partner finishes early, nudge them when they run long")
    func duoAdvice() {
        let lifting = PartnerClock(name: "Alex", setStartedAt: t0)
        let done = PartnerClock(name: "Alex")

        #expect(RestAdvice(rest: rest, partner: lifting, at: at(30)) == .partnerLifting(name: "Alex"))
        #expect(RestAdvice(rest: rest, partner: lifting, at: at(200)).message == "Alex is lifting")
        #expect(RestAdvice(rest: rest, partner: lifting, at: at(250)) == .nudgePartner(name: "Alex"))
        #expect(RestAdvice.nudgePartner(name: "Alex").message == "Alex, time to wrap up your set")

        #expect(RestAdvice(rest: rest, partner: done, at: at(80)) == .waitMore(seconds: 40))
        #expect(RestAdvice(rest: rest, partner: done, at: at(80)).message == "Wait 0:40 more")
        #expect(RestAdvice(rest: rest, partner: done, at: at(119.5)) == .waitMore(seconds: 1))
        #expect(RestAdvice(rest: rest, partner: done, at: at(150)) == .goodToGo)
        #expect(RestAdvice(rest: rest, partner: done, at: at(300)) == .restIsLong)
    }

    @Test("The short-rest warning is for compound lifts under the minimum only")
    func shortRestWarning() {
        #expect(rest.warnsOfShortRest(at: at(90), isCompound: true))
        #expect(!rest.warnsOfShortRest(at: at(90), isCompound: false))
        #expect(!rest.warnsOfShortRest(at: at(120), isCompound: true))
        #expect(RestTimer.shortRestMessage == "Short rest, expect fewer reps")
    }

    // MARK: Target suggestions

    @Test("Three consistent sessions suggest the typical rest, rounded to 15 s")
    func suggestion() throws {
        let suggestion = try #require(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: range,
            sessions: [[200, 210, 190], [205], [195, 200, 260]]
        ))
        #expect(suggestion.typicalRestSeconds == 200)
        #expect(suggestion.suggestedTarget == 195)
        #expect(suggestion.currentTarget == 180)
        #expect(suggestion.message == "You usually rest 3:20 on Squat. Set target to 3:15?")
        #expect(suggestion.acceptTitle == "Set 3:15")
        #expect(suggestion.applied(to: range) == RestRange(min: 120, target: 195, max: 240))
    }

    @Test("No suggestion without three sessions, for small differences, or for mixed habits")
    func noSuggestion() {
        let make = { (sessions: [[TimeInterval]]) in
            RestTargetSuggestion.make(exerciseName: "Squat", range: range, sessions: sessions)
        }
        #expect(make([[200], [205]]) == nil)
        #expect(make([[200], [], [205]]) == nil)
        #expect(make([[190], [188], [192]]) == nil)
        // Median 3:50, but only two of three sessions are long.
        #expect(make([[240], [150], [230]]) == nil)
        #expect(make([[.nan], [.infinity], [-5]]) == nil)
        #expect(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: RestRange(min: 200, target: 100, max: 50),
            sessions: [[200], [200], [200]]
        ) == nil)
    }

    @Test("Shorter habits suggest a lower target; three of four sessions is consistent")
    func shorterHabit() throws {
        let suggestion = try #require(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: range,
            sessions: [[140], [150], [182], [145]]
        ))
        #expect(suggestion.typicalRestSeconds == 148)
        #expect(suggestion.suggestedTarget == 150)
        #expect(suggestion.message == "You usually rest 2:28 on Squat. Set target to 2:30?")
    }

    @Test("Suggestions never leave the rest range")
    func clamped() throws {
        let long = try #require(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: range,
            sessions: [[300], [310], [290]]
        ))
        #expect(long.suggestedTarget == 240)
        #expect(long.message == "You usually rest 5:00 on Squat. Set target to 4:00?")

        let short = try #require(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: range,
            sessions: [[60], [70], [65]]
        ))
        #expect(short.suggestedTarget == 120)

        let alreadyAtMaximum = RestRange(min: 120, target: 240, max: 240)
        #expect(RestTargetSuggestion.make(exerciseName: "Squat", range: alreadyAtMaximum, sessions: [[300], [310], [290]]) == nil)
    }

    @Test("Only the five most recent sessions count")
    func recentSessionsOnly() {
        let recentOnTarget: [[TimeInterval]] = Array(repeating: [180], count: 5)
        let oldAndLong: [[TimeInterval]] = Array(repeating: [235], count: 4)
        #expect(RestTargetSuggestion.make(exerciseName: "Squat", range: range, sessions: recentOnTarget + oldAndLong) == nil)
        #expect(RestTargetSuggestion.make(exerciseName: "Squat", range: range, sessions: oldAndLong + recentOnTarget)?.suggestedTarget == 240)
    }

    @Test("A dismissal silences the same suggestion until the evidence or the target changes")
    func dismissal() throws {
        let suggestion = try #require(RestTargetSuggestion.make(
            exerciseName: "Squat",
            range: range,
            sessions: [[200], [200], [200]]
        ))
        #expect(!suggestion.isSilenced(by: nil))
        #expect(suggestion.isSilenced(by: suggestion.dismissal))
        #expect(!suggestion.isSilenced(by: RestSuggestionDismissal(currentTarget: 180, suggestedTarget: 210)))
        #expect(!suggestion.isSilenced(by: RestSuggestionDismissal(currentTarget: 165, suggestedTarget: 195)))

        let data = try JSONEncoder().encode(suggestion.dismissal)
        #expect(try JSONDecoder().decode(RestSuggestionDismissal.self, from: data) == suggestion.dismissal)
    }

    @Test("Rests between sets skip the first set's and unmeasured ones")
    func restsBetweenSets() {
        let rests = RestTargetSuggestion.restsBetweenSets([
            (completedAt: at(600), restBefore: 190),
            (completedAt: at(10), restBefore: 400),
            (completedAt: at(300), restBefore: nil),
            (completedAt: at(900), restBefore: 210),
        ])
        #expect(rests == [190, 210])
        #expect(RestTargetSuggestion.restsBetweenSets([]).isEmpty)
        #expect(RestTargetSuggestion.median([1, 4, 2, 3]) == 2.5)
        #expect(RestTargetSuggestion.median([]) == 0)
    }

    // MARK: Duo sync

    @Test("Hand-overs are early, in range or long against the user's rest range")
    func duoSync() {
        func turn(_ partnerSeconds: TimeInterval) -> DuoSyncTally.Turn {
            DuoSyncTally.Turn(myRestStartedAt: t0, partnerFinishedAt: at(partnerSeconds), range: range)
        }
        #expect(DuoSyncTally.outcome(of: turn(80)) == .finishedEarly)
        #expect(DuoSyncTally.outcome(of: turn(150)) == .inRange)
        #expect(DuoSyncTally.outcome(of: turn(260)) == .ranLong)
        #expect(DuoSyncTally.outcome(of: turn(-30)) == nil)
        #expect(DuoSyncTally.outcome(of: turn(RestMeasurement.maximumRest + 1)) == nil)

        let tally = DuoSyncTally.make([turn(80), turn(90), turn(150), turn(260), turn(-30)])
        #expect(tally == DuoSyncTally(finishedEarly: 2, ranLong: 1, measured: 4))
    }

    // MARK: Summary

    @Test("The summary shows the share of sets rested in range")
    func restedInRange() throws {
        let summary = WorkoutSummary.make(
            exercises: [
                .init(name: "Squat", sets: [PerformedSet(weightKg: 100, reps: 5)], restStatuses: [.inRange, .under]),
                .init(name: "Curl", sets: [PerformedSet(weightKg: 12, reps: 10)], restStatuses: [.inRange]),
            ],
            startedAt: t0,
            endedAt: at(3_600),
            duoSync: DuoSyncTally(finishedEarly: 1, ranLong: 0, measured: 3)
        )
        let share = try #require(summary.restedInRange)
        #expect(share.inRange == 2)
        #expect(share.measured == 3)
        #expect(share.percent == 67)
        #expect(summary.duoSync?.finishedEarly == 1)

        let unmeasured = WorkoutSummary.make(exercises: [.init(name: "Squat", sets: [])], startedAt: t0, endedAt: at(60))
        #expect(unmeasured.restedInRange == nil)
        #expect(unmeasured.duoSync == nil)
        #expect(WorkoutSummary.RestShare(inRange: 0, measured: 0).percent == 0)
    }

    // MARK: Partner names

    @Test("Partner names are trimmed and limited to 20 characters")
    func partnerNames() {
        #expect(PartnerNameRules.validated("  Alex   Smith ") == "Alex Smith")
        #expect(PartnerNameRules.validated("   ") == nil)
        #expect(PartnerNameRules.validated(String(repeating: "a", count: 20)) != nil)
        #expect(PartnerNameRules.validated(String(repeating: "a", count: 21)) == nil)
        #expect(PartnerNameRules.requirement == "Enter a name of 1–20 characters.")
    }
}
