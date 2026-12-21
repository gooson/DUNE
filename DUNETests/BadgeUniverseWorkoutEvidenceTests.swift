import Foundation
import Testing
@testable import DUNE

@Suite("Badge universe workout evidence")
struct BadgeUniverseWorkoutEvidenceTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ year: Int, _ month: Int = 1, _ day: Int = 1) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
    private func session(_ id: String, date: Date, distance: Double? = nil,
                         activity: WorkoutActivityType = .running, floors: Double? = nil,
                         seconds: Double = 600) -> WorkoutBadgeHistoryRecovery.Session {
        .init(workout: .init(id: id, type: activity.rawValue, activityType: activity,
            duration: seconds, calories: nil, distance: distance, date: date,
            flightsClimbed: floors))
    }
    private func values(_ series: String, _ evidence: [BadgeUniverseEvidence]) -> [Double] {
        evidence.filter { $0.series == series }.map(\.value)
    }

    @Test("15 km evidence preserves the first achievement date and later maximum")
    func distanceDates() {
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [
            session("later", date: date(2025, 3), distance: 21_000),
            session("first", date: date(2024, 3), distance: 15_000),
            session("earlier", date: date(2023, 3), distance: 10_000)
        ], now: date(2026), calendar: calendar)
        let qualifying = evidence.filter { $0.series == "sport.running.distance" && $0.value >= 15 }
        #expect(qualifying.first?.date == date(2024, 3))
        #expect(qualifying.map(\.value).max() == 21)
        #expect(values("sport.running.journey", evidence) == [10, 25, 46])
    }

    @Test("Floor badges require measured or console floors and reject estimates")
    func exactFloors() {
        var estimated = session("estimate", date: date(2024), activity: .stairClimbing)
        estimated.stairMetrics = .init(floors: .estimated(200))
        var console = session("console", date: date(2024, 3), activity: .stairClimbing)
        console.stairMetrics = .init(floors: .console(23))
        let measured = session("measured", date: date(2024, 2), activity: .stairClimbing, floors: 17.5)
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [estimated, console, measured],
            now: date(2025), calendar: calendar)
        #expect(values("sport.stairClimbing.floors", evidence) == [17.5, 23])
        #expect(values("sport.stairClimbing.floors.total", evidence) == [17.5, 40.5])
    }

    @Test("Load and repetition thresholds must occur in the same completed set")
    func sameSetAndBaseline() {
        let detail = BadgeUniverseWorkoutAggregation.Detail(exerciseID: "barbell-bench-press", equipment: "barbell", sets: [
            .init(id: "heavy", weight: 100, reps: 1),
            .init(id: "reps", weight: 40, reps: 10)
        ])
        let later = BadgeUniverseWorkoutAggregation.Detail(exerciseID: "barbell-bench-press", equipment: "barbell", sets: [
            .init(id: "later", weight: 60, reps: 10)
        ])
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [
            session("first", date: date(2024)), session("later", date: date(2024, 2))
        ], details: ["first": detail, "later": later], now: date(2025), calendar: calendar)
        #expect(values("exercise.barbell-bench-press.load-reps.10", evidence) == [40, 60])
        #expect(values("exercise.barbell-bench-press.repmax.10", evidence) == [40, 60])
        #expect(values("exercise.barbell-bench-press.progress", evidence) == [50])
        #expect(values("exercise.barbell-bench-press.volume", evidence) == [500, 1_100])
    }

    @Test("Duplicate sessions and duplicate set identifiers do not inflate cumulative totals")
    func duplicates() {
        let workout = session("same", date: date(2024))
        let set = BadgeUniverseWorkoutAggregation.CompletedSet(id: "set", weight: 20, reps: 5)
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [workout, workout],
            details: ["same": .init(exerciseID: "barbell-bench-press", sets: [set, set])],
            now: date(2025), calendar: calendar)
        #expect(values("all.sessions", evidence) == [1])
        #expect(values("exercise.barbell-bench-press.volume", evidence) == [100])
    }

    @Test("Annual totals reset while lifetime totals continue")
    func annualRollover() {
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [
            session("old", date: date(2024, 12, 31), distance: 15_000),
            session("new", date: date(2025), distance: 5_000)
        ], now: date(2026), calendar: calendar)
        #expect(values("annual.workouts", evidence) == [1, 1])
        #expect(values("annual.running", evidence) == [15, 5])
        #expect(values("sport.running.journey", evidence) == [15, 20])
    }

    @Test("Invalid measurements and future sessions cannot create evidence")
    func invalids() {
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [
            session("nan", date: date(2024), distance: .nan, seconds: .nan),
            session("negative", date: date(2024), distance: -1, seconds: -1),
            session("future", date: date(2027), distance: 50_000),
            session("valid", date: date(2024), distance: .infinity)
        ], now: date(2025), calendar: calendar)
        #expect(values("all.sessions", evidence) == [1])
        #expect(values("sport.running.distance", evidence).isEmpty)
        #expect(evidence.allSatisfy { $0.value.isFinite && $0.value > 0 })
    }

    @Test("Repetition and hold totals use actual completed set measurements and distinct dates")
    func bodyweightAndHold() {
        let sessions = [session("a", date: date(2024)), session("b", date: date(2024)),
                        session("c", date: date(2024, 1, 2))]
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: sessions, details: [
            "a": .init(exerciseID: "push-up", sets: [.init(id: "a", reps: 15)]),
            "b": .init(exerciseID: "push-up", sets: [.init(id: "b", reps: 20)]),
            "c": .init(exerciseID: "plank", sets: [.init(id: "c", duration: 120)])
        ], now: date(2025), calendar: calendar)
        #expect(values("exercise.push-up.cumulative_reps", evidence) == [15, 35])
        #expect(values("exercise.push-up.days", evidence) == [1, 1])
        #expect(values("exercise.plank.hold", evidence) == [120])
        #expect(values("exercise.plank.total_duration", evidence) == [2])
    }
    @Test("Timed splits require an actual exact-length completed segment")
    func actualSplits() {
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: [session("run", date: date(2024), distance: 15_000)],
            details: ["run": .init(sets: [
                .init(id: "exact", duration: 240, distanceMeters: 1_000),
                .init(id: "partial", duration: 200, distanceMeters: 900)
            ])], now: date(2025), calendar: calendar)
        #expect(values("run.split.1000", evidence) == [240])
        #expect(values("run.split.5000", evidence).isEmpty)
    }

    @Test("Linked local and HealthKit records are merged before replay")
    func linkedRecords() {
        let id = UUID()
        let remote = session("health-id", date: date(2024), distance: 15_000)
        var local = remote
        local.localRecordID = id
        let merged = WorkoutBadgeHistoryRecovery.sessions(workouts: [remote.workout], local: [local], excluding: [])
        let evidence = BadgeUniverseWorkoutAggregation.evidence(sessions: merged, now: date(2025), calendar: calendar)
        #expect(values("all.sessions", evidence) == [1])
        #expect(values("sport.running.journey", evidence) == [15])
        #expect(WorkoutBadgeHistoryRecovery.sessions(workouts: [remote.workout], local: [local],
            excluding: ["health-id"]).isEmpty)
    }

}
