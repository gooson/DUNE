import Foundation
import Testing
@testable import DUNE

@Suite("CompetitionScoreCalculator")
struct CompetitionScoreCalculatorTests {
    private typealias Workout = CompetitionScoreCalculator.Workout
    private typealias Sample = CardioWorkoutDetail.DistanceSample
    private let week = CompetitionWeek.containing(Date(timeIntervalSinceReferenceDate: 0))

    private func interval(_ offset: Double, _ seconds: Double) -> DateInterval {
        DateInterval(start: week.start.addingTimeInterval(offset), duration: seconds)
    }

    private func workout(_ offset: Double, _ seconds: Double, active: Double? = nil) -> Workout {
        Workout(id: UUID(), interval: interval(offset, seconds), activeSeconds: active ?? seconds)
    }

    private func scores(_ workouts: [Workout]) -> CompetitionScores {
        CompetitionScoreCalculator.scores(week: week, now: week.end, workouts: workouts)
    }

    @Test("Iron Total sums actual weights and repetitions, rounds once and ignores invalid and duplicate sets")
    func ironTotal() throws {
        let first = CompetitionStrengthScore.WeightedSet(id: UUID(), weightKg: 80.25, reps: 10)
        let valid = CompetitionStrengthScore.WeightedSet(id: UUID(), weightKg: 100, reps: 8)
        let record = CompetitionStrengthScore.Contribution(id: UUID(), date: week.start, exerciseName: "Bench", sets: [
            first, valid, first,
            .init(id: UUID(), weightKg: .nan, reps: 8),
            .init(id: UUID(), weightKg: 0, reps: 8),
            .init(id: UUID(), weightKg: 501, reps: 8),
            .init(id: UUID(), weightKg: 100, reps: 0),
            .init(id: UUID(), weightKg: 100, reps: 1001)
        ])
        let duplicateSet = CompetitionStrengthScore.Contribution(id: UUID(), date: week.start.addingTimeInterval(1), exerciseName: "Bench", sets: [valid])
        let previous = CompetitionStrengthScore.Contribution(id: UUID(), date: week.start.addingTimeInterval(-1), exerciseName: "Bench", sets: [first])
        let future = CompetitionStrengthScore.Contribution(id: UUID(), date: week.end.addingTimeInterval(-1), exerciseName: "Bench", sets: [.init(id: UUID(), weightKg: 100, reps: 10)])
        let total = try #require(CompetitionScoreCalculator.strengthScore(week: week, now: week.start.addingTimeInterval(60), records: [record, record, duplicateSet, previous, future]))
        #expect(total.kilograms == 1603)
        #expect(total.contributions.count == 1)
        #expect(total.setCount == 2)
        #expect(total.contributions.first?.volumeKg == 1602.5)
    }

    @Test("Iron Total respects the exclusive end of a round and distinguishes known empty records")
    func ironTotalBoundaries() throws {
        let next = CompetitionStrengthScore.Contribution(id: UUID(), date: week.end, exerciseName: "Squat", sets: [.init(id: UUID(), weightKg: 100, reps: 8)])
        let empty = try #require(CompetitionScoreCalculator.strengthScore(week: week, now: week.end, records: [next]))
        #expect(empty.kilograms == nil)
        #expect(empty.setCount == 0)
        #expect(CompetitionScoreCalculator.strengthScore(week: .containing(week.end), now: week.end, records: [next])?.kilograms == 800)
    }

    @Test("Conflicting copies of an existing set do not publish an arbitrary total")
    func conflictingIronTotalSet() {
        let id = UUID()
        let setID = UUID()
        func record(_ weight: Double) -> CompetitionStrengthScore.Contribution {
            .init(id: id, date: week.start, exerciseName: "Bench", sets: [.init(id: setID, weightKg: weight, reps: 10)])
        }
        #expect(CompetitionScoreCalculator.strengthScore(week: week, now: week.end, records: [record(80), record(85)]) == nil)
        #expect(CompetitionScoreCalculator.strengthScore(week: week, now: week.end, records: [record(85), record(80)]) == nil)
        #expect(CompetitionScoreCalculator.strengthScore(week: week, now: week.end, records: [record(0), record(80)])?.kilograms == 800)
    }

    @Test("Week rolls over at Monday 00:00 KST even across DST and calendar years")
    func utcBoundary() throws {
        let monday = try Date("2026-03-09T00:00:00+09:00", strategy: .iso8601)
        let previous = CompetitionWeek.containing(monday.addingTimeInterval(-0.01))
        #expect(previous.end == monday)
        #expect(previous.end.timeIntervalSince(previous.start) == 604_800)
        #expect(CompetitionWeek.containing(monday).start == monday)
        #expect(CompetitionWeek.containing(week.start.addingTimeInterval(-1)).end == week.start)
    }

    @Test("The shortened preseason scores only its own dates and splits at KST midnight")
    func preseasonScoringDays() throws {
        let opening = CompetitionPreseason.week
        let nextMidnight = try Date("2026-12-23T00:00:00+09:00", strategy: .iso8601)
        #expect(opening.scoringDays.count == 6)
        #expect(opening.scoringDays.first?.start == opening.start)
        #expect(opening.scoringDays.first?.end == nextMidnight)
        #expect(opening.scoringDays.last?.end == opening.end)
        let evidence = CompetitionScoreCalculator.Workout(
            id: UUID(), interval: DateInterval(start: opening.start.addingTimeInterval(-60), duration: 120),
            activeSeconds: 120
        )
        let result = CompetitionScoreCalculator.scores(week: opening, now: opening.end, workouts: [evidence])
        #expect(result.days.first?.activeMinutes == 1)
        #expect(result.days.count == 6)
    }

    @Test("Each day rounds down and caps independently")
    func dailyPoints() {
        let result = scores([17, 18, 1_440, 1_799, 1_800, 3_600].enumerated().map {
            workout(Double($0.offset) * 86_400, Double($0.element))
        })
        #expect(result.days.map(\.points) == [0, 1, 80, 99, 100, 100, nil])
        #expect(result.days.map(\.activeMinutes) == [0, 0, 24, 29, 30, 60, nil])
        #expect(result.score(for: .weeklyActivity) == 380)
        #expect(scores((0..<7).map { workout(Double($0) * 86_400, 3_600) }).activityPoints == 700)
    }

    @Test("Duplicates, adjacent periods, partial overlaps and unknown pause locations")
    func overlappingWorkouts() {
        let first = workout(0, 600)
        var duplicate = workout(900, 600)
        duplicate.externalID = first.id
        #expect(scores([first, first, duplicate]).days.first?.activeMinutes == 10)
        #expect(scores([first, workout(600, 600), workout(300, 600)]).days.first?.activeMinutes == 20)
        #expect(scores([first, workout(300, 600, active: 480)]).days.first?.activeMinutes == 13)
        #expect(scores([workout(0, 600, active: 420), workout(120, 600, active: 360)]).days.first?.activeMinutes == 7)
    }

    @Test("Only provable activity survives a scoring day or week boundary")
    func crossingBoundaries() {
        var crossing = workout(86_400 - 600, 1_200, active: 900)
        #expect(scores([crossing]).days.prefix(2).map(\.activeMinutes) == [5, 5])
        crossing.pauses = [interval(86_400 - 120, 300)]
        #expect(scores([crossing]).days.prefix(2).map(\.activeMinutes) == [8, 7])
        #expect(scores([workout(-600, 900)]).days.first?.activeMinutes == 5)
        #expect(scores([workout(-600, 900, active: 600)]).activityPoints == nil)
    }

    @Test("Missing, deleted, future, invalid and sub-point workouts never trigger a zero submission")
    func missingOrInvalid() {
        #expect(scores([workout(0, 900)]).activityPoints == 50)
        for workouts in [[], [workout(0, 17)], [workout(0, 0)], [workout(0, 3_600, active: .nan)],
                         [workout(0, 900, active: -1)], [workout(0, 900, active: .infinity)],
                         [workout(0, 900, active: 901)], [workout(0, 86_401)], [workout(604_799, 120)]] {
            let result = scores(workouts)
            #expect(result.activityPoints == nil)
            #expect(result.fiveKSeconds == nil)
        }
    }

    private func run(offset: Double = 0, seconds: Double = 60, gap: Double = 0) -> Workout {
        var result = workout(offset, seconds * 25 + gap, active: seconds * 25)
        result.runningDistances = (0..<25).map { index in
            let start = offset + seconds * Double(index) + (index >= 10 ? gap : 0)
            return Sample(interval: interval(start, seconds), meters: 200)
        }
        if gap > 0 { result.pauses = [interval(offset + seconds * 10, gap)] }
        return result
    }

    @Test("A 10-minute summary and 25-minute run share activity identity independently of 5K evidence")
    func duplicateRuns() throws {
        let summaryID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let runID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let sharedID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000003"))
        let bounds = interval(0, 1_500)
        let imported = Workout(
            id: summaryID, externalID: sharedID, interval: bounds, activeSeconds: 600,
            runningDistances: [Sample(interval: bounds, meters: 5_000)]
        )
        var measured = Workout(
            id: runID, externalID: sharedID, interval: bounds, activeSeconds: 1_500,
            runningDistances: run().runningDistances
        )
        let result = scores([imported, measured])
        #expect(result == scores([measured, imported]))
        #expect(result.fiveKSeconds == 1_500)
        #expect(result.days.first?.activeMinutes == 10)
        #expect(result.activityPoints == 33)
        measured.runningDistances = []
        let weekly = CompetitionScoreCalculator.scores(
            week: week, now: week.end, workouts: [measured, imported], events: [.weeklyActivity]
        )
        #expect(weekly.activityPoints == result.activityPoints)
        #expect(weekly.days == result.days)
        #expect(weekly.fiveKSeconds == nil)
        measured.distanceUnavailable = true
        #expect(scores([imported, measured]) == weekly)
        #expect(scores([measured, imported]) == weekly)
    }

    @Test("Return only requested event scores")
    func eventSelection() {
        let activity = CompetitionScoreCalculator.scores(
            week: week, now: week.end, workouts: [run()], events: [.weeklyActivity]
        )
        #expect(activity.fiveKSeconds == nil)
        #expect(activity.activityPoints == 83)
        let fiveK = CompetitionScoreCalculator.scores(
            week: week, now: week.end, workouts: [run()], events: [.fiveK]
        )
        #expect(fiveK.fiveKSeconds == 1_500)
        #expect(fiveK.activityPoints == nil)
        #expect(fiveK.days.allSatisfy { $0.activeMinutes == nil })
    }

    @Test("A single distance read failure suppresses all 5K submissions and retains activity")
    func unavailableRun() async throws {
        let failed = try await CompetitionEvidenceService.addingDistances(to: workout(3_600, 300)) {
            throw URLError(.cannotLoadFromNetwork)
        }
        let result = scores([run(), failed])
        #expect(result.fiveKSeconds == nil)
        #expect(result.activityPoints == 100)
        await #expect(throws: CancellationError.self) {
            try await CompetitionEvidenceService.addingDistances(to: failed) { throw CancellationError() }
        }
    }

    @Test("A continuous run includes pauses in elapsed seconds and keeps the weekly best")
    func fastestRun() {
        let paused = run(gap: 95)
        #expect(scores([paused]).score(for: .fiveK) == 1_595)
        #expect(scores([paused]).days.first?.activeMinutes == 25)
        let faster = run(offset: 3_600, seconds: 53)
        #expect(scores([paused, faster, run(offset: 7_200)]).fiveKSeconds == 1_325)
        #expect(scores([run(gap: 0.25)]).fiveKSeconds == 1_501)
    }

    @Test("An existing 15 km run is rescored the next day with every sample gap in elapsed time", arguments: [0.0, 0.001, 0.01, 0.011, 0.25, 1.0, 2.5])
    func longRunWithTimestampGaps(gap: Double) throws {
        let opening = CompetitionPreseason.week
        let start = opening.start.addingTimeInterval(3_600.004)
        var elapsed = 0.0
        let samples = (0..<75).map { index in
            let duration: TimeInterval = (25..<50).contains(index) ? 48 : 60
            let sampleStart = opening.start.addingTimeInterval(3_600.004 + elapsed + Double(index) * gap)
            elapsed += duration
            return Sample(interval: DateInterval(start: sampleStart, duration: duration), meters: 200)
        }
        if gap == 0.01 {
            #expect(zip(samples, samples.dropFirst()).contains { previous, next in
                next.interval.start.timeIntervalSince(previous.interval.end) > gap
            })
        }
        let last = try #require(samples.last)
        let bounds = DateInterval(start: start, end: last.interval.end)
        let entry = Workout(id: UUID(), interval: bounds, activeSeconds: bounds.duration, runningDistances: samples)
        let nextDay = opening.start.addingTimeInterval(86_400)
        let score = CompetitionScoreCalculator.scores(week: opening, now: nextDay, workouts: [entry]).fiveKSeconds
        let expected = Int(ceil(1_200 + 24 * gap))
        #expect(score == expected)
    }

    @Test("An unlocated pause does not erase measured distance and still costs elapsed time")
    func unlocatedPause() {
        var entry = run(gap: 95)
        entry.pauses = []
        #expect(scores([entry]).fiveKSeconds == 1_595)
        var impossible = workout(0, 1_500, active: 1)
        impossible.runningDistances = run().runningDistances
        #expect(scores([impossible]).fiveKSeconds == nil)
    }

    @Test("Either 5 km endpoint can fall inside an individual distance sample")
    func interpolatedEndpoints() {
        var first = workout(0, 1_560)
        first.runningDistances = [Sample(interval: interval(0, 60), meters: 100)]
        first.runningDistances += run(offset: 60).runningDistances.dropLast()
        first.runningDistances.append(Sample(interval: interval(1_500, 60), meters: 150))
        #expect(scores([first]).fiveKSeconds == 1_530)
        var last = first
        last.runningDistances[0] = Sample(interval: interval(0, 60), meters: 150)
        last.runningDistances[25] = Sample(interval: interval(1_500, 60), meters: 100)
        #expect(scores([last]).fiveKSeconds == 1_530)
    }

    @Test("Reject totals, spikes, missing evidence, and attempts assembled from separate workouts")
    func invalidDistance() {
        var entry = run()
        entry.runningDistances = [Sample(interval: entry.interval, meters: 5_000)]
        #expect(scores([entry]).fiveKSeconds == nil)
        for meters in [Double.nan, .infinity, -1, 1_000, 199] {
            entry = run()
            entry.runningDistances[10] = Sample(interval: interval(600, 60), meters: meters)
            #expect(scores([entry]).fiveKSeconds == nil)
        }
        entry = run()
        entry.runningDistances.insert(entry.runningDistances[10], at: 10)
        #expect(scores([entry]).fiveKSeconds == 1_500)
        entry = run()
        entry.runningDistances[10] = Sample(interval: interval(601, 59), meters: 200)
        #expect(scores([entry]).fiveKSeconds == 1_500)
        #expect(scores([run(offset: -10)]).fiveKSeconds == nil)
        var left = run()
        var right = run(offset: 1_500)
        left.runningDistances.removeLast()
        right.runningDistances.removeFirst()
        #expect(scores([left, right]).fiveKSeconds == nil)
        left.runningDistances.insert(left.runningDistances[10], at: 10)
        #expect(scores([left]).fiveKSeconds == nil)
    }
}
