import Foundation
import Testing
@testable import DUNE

@Suite("SeasonalMissionEvaluator")
struct SeasonalMissionEvaluatorTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private var start: Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))! }

    private func occurrence(_ goals: [SeasonalMissionGoal], days: Int = 1) -> SeasonalMissionOccurrence {
        let text = SeasonalMissionText(en: "Test", ko: "시험", ja: "テスト")
        let definition = SeasonalMissionDefinition(id: "test-event", regionCode: nil, title: text, badgeTitle: text,
            sourceURL: "https://example.com", goals: goals, assetName: "SeasonalMission-test-event", missionText: text,
            recurrence: SeasonalMissionRecurrence(kind: .fixed, month: 1, day: 1, durationDays: days))
        return definition.occurrence(year: 2027, calendar: calendar)!
    }

    private func workout(_ id: String = "a", offset: Double = 0, duration: Double = 1200,
                         distance: Double? = nil, activity: WorkoutActivityType = .walking) -> SeasonalMissionWorkout {
        SeasonalMissionWorkout(id: id, start: start.addingTimeInterval(offset), duration: duration,
                               distanceMeters: distance, activityType: activity)
    }

    @Test("Unavailable evidence is nil; successfully read empty evidence is zero")
    func availability() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 20)])
        #expect(SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(), calendar: calendar) == nil)
        let empty = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: []), calendar: calendar)
        #expect(empty?.value == 0)
        #expect(empty?.isComplete == false)
    }

    @Test("Duplicate IDs and HealthKit/local mirrors do not double count")
    func duplicates() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 40)])
        let samples = [workout(), workout(), workout("local", offset: 30, duration: 1200)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: samples), calendar: calendar)
        #expect(result?.value == 20)
        #expect(result?.isComplete == false)
    }

    @Test("Overlapping workout intervals count their union")
    func overlappingIntervals() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 30)])
        let samples = [workout(), workout("b", offset: 600, duration: 1200, activity: .running)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: samples), calendar: calendar)
        #expect(result?.value == 30)
        #expect(result?.isComplete == true)
    }

    @Test("Closing boundary is exclusive and duration is clipped")
    func eventBoundary() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 20)])
        let samples = [workout("previous", offset: -1200), workout("last", offset: 85800), workout("next", offset: 86400)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: samples), calendar: calendar)
        #expect(result?.value == 10)
    }

    @Test("Minutes aggregate only eligible activity types")
    func activities() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 20, activityTypes: [.cycling])])
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: [workout(), workout("b", activity: .cycling)]), calendar: calendar)
        #expect(result?.value == 20)
    }

    @Test("Distance rejects invalid values and workouts straddling event end")
    func distance() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMeters, target: 815, activityTypes: [.walking])])
        let samples = [workout(distance: 815), workout("b", offset: 3600, distance: .nan),
                       workout("c", offset: 7200, distance: -5), workout("last", offset: 86000, distance: 1000)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: samples), calendar: calendar)
        #expect(result?.value == 815)
        #expect(result?.isComplete == true)
    }

    @Test("Day goals require daily threshold and distinct calendar days")
    func distinctDays() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutDays, target: 2, minimumMinutesPerDay: 15)], days: 31)
        let samples = [workout(duration: 600), workout("b", offset: 3600, duration: 300),
                       workout("c", offset: 86400, duration: 899), workout("d", offset: 172800, duration: 900)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: samples), calendar: calendar)
        #expect(result?.value == 2)
        #expect(result?.ratio == 1)
    }

    @Test("Any-of goal can complete despite another unavailable source")
    func anyOf() {
        let event = occurrence([SeasonalMissionGoal(metric: .mindfulMinutes, target: 5),
                                SeasonalMissionGoal(metric: .workoutMinutes, target: 15, activityTypes: [.walking])])
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: [workout()]), calendar: calendar)
        #expect(result?.goal.metric == .workoutMinutes)
        #expect(result?.isComplete == true)
    }

    @Test("Mindful sessions are clipped and merged across data sources")
    func mindful() {
        let event = occurrence([SeasonalMissionGoal(metric: .mindfulMinutes, target: 5)])
        let intervals = [DateInterval(start: start.addingTimeInterval(-60), duration: 240),
                         DateInterval(start: start.addingTimeInterval(120), duration: 180)]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(mindfulIntervals: intervals), calendar: calendar)
        #expect(result?.value == 5)
        #expect(result?.isComplete == true)
    }

    @Test("Sleep records count distinct wake dates within the event")
    func sleep() {
        let event = occurrence([SeasonalMissionGoal(metric: .sleepDays, target: 2)], days: 3)
        let dates = [start, start.addingTimeInterval(3600), start.addingTimeInterval(86400), event.end]
        let result = SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(sleepDates: dates), calendar: calendar)
        #expect(result?.value == 2)
    }

    @Test("Nonfinite, negative and implausibly long workouts are ignored")
    func invalidSensorValues() {
        let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: 20)])
        let invalid = [workout(duration: .nan), workout("b", duration: .infinity),
                       workout("c", duration: -1), workout("d", duration: 86401)]
        #expect(SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: invalid), calendar: calendar)?.value == 0)
    }

    @Test("Invalid targets cannot produce completion")
    func invalidTargets() {
        for target in [0, -1, Double.nan, Double.infinity] {
            let event = occurrence([SeasonalMissionGoal(metric: .workoutMinutes, target: target)])
            #expect(SeasonalMissionEvaluator.evaluate(event, evidence: SeasonalMissionEvidence(workouts: [workout()]), calendar: calendar) == nil)
        }
    }

    @Test("Persisted award retains its edition and performance snapshot")
    func awardRoundTrip() throws {
        let award = SeasonalMissionAward(occurrenceID: "test-event:2027", eventID: "test-event", year: 2027,
            earnedAt: start, value: 22, target: 20, metric: .workoutMinutes, artworkVersion: 1)
        #expect(try JSONDecoder().decode(SeasonalMissionAward.self, from: JSONEncoder().encode(award)) == award)
    }

    @Test("Overlapping distance recordings credit only their largest distance")
    func overlappingDistance() {
        let event = occurrence([.init(metric: .workoutMeters, target: 2000)])
        let samples = [workout("phone", duration: 1800, distance: 1000),
                       workout("watch", offset: 300, duration: 1200, distance: 1200, activity: .running)]
        for input in [samples, Array(samples.reversed())] {
            let result = SeasonalMissionEvaluator.evaluate(event, evidence: .init(workouts: input), calendar: calendar)
            #expect(result?.value == 1200)
            #expect(result?.isComplete == false)
        }
    }

    @Test("Connected overlaps use one maximum while sequential sessions add")
    func chainedAndSequentialDistance() {
        let event = occurrence([.init(metric: .workoutMeters, target: 2500)])
        let samples = [workout("a", duration: 600, distance: 400),
                       workout("b", offset: 500, duration: 600, distance: 800),
                       workout("c", offset: 1000, duration: 600, distance: 600),
                       workout("d", offset: 1600, duration: 600, distance: 900),
                       workout("e", offset: 3000, duration: 600, distance: 800)]
        #expect(SeasonalMissionEvaluator.evaluate(event, evidence: .init(workouts: samples), calendar: calendar)?.value == 2500)
    }

    @Test("Short back-to-back sessions are not collapsed by proximity dedup")
    func shortSequentialWorkouts() {
        let event = occurrence([.init(metric: .workoutMeters, target: 200)])
        let samples = [workout("a", duration: 60, distance: 100),
                       workout("b", offset: 60, duration: 60, distance: 100)]
        #expect(SeasonalMissionEvaluator.evaluate(event, evidence: .init(workouts: samples), calendar: calendar)?.value == 200)
        let minutes = occurrence([.init(metric: .workoutMinutes, target: 2)])
        #expect(SeasonalMissionEvaluator.evaluate(minutes, evidence: .init(workouts: samples), calendar: calendar)?.value == 2)
        let days = occurrence([.init(metric: .workoutDays, target: 1, minimumMinutesPerDay: 2)])
        #expect(SeasonalMissionEvaluator.evaluate(days, evidence: .init(workouts: samples), calendar: calendar)?.value == 1)
    }

    @Test("Invalid distances never perturb duplicate ordering or valid totals")
    func invalidDistanceOrdering() {
        let event = occurrence([.init(metric: .workoutMeters, target: 815)])
        for invalid in [Double.nan, .infinity, -.infinity, -1, 1_000_001] {
            let samples = [workout("same", distance: invalid), workout("same", distance: 815)]
            for input in [samples, Array(samples.reversed())] {
                #expect(SeasonalMissionEvaluator.evaluate(event, evidence: .init(workouts: input), calendar: calendar)?.value == 815)
                let minutes = occurrence([.init(metric: .workoutMinutes, target: 20)])
                #expect(SeasonalMissionEvaluator.evaluate(minutes, evidence: .init(workouts: input), calendar: calendar)?.value == 20)
            }
        }
    }

}
