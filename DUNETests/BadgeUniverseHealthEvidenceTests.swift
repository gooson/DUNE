import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("BadgeUniverseHealthEvidence")
struct BadgeUniverseHealthEvidenceTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2025, month: 12, day: day, hour: hour))!
    }
    private func point(_ day: Int, value: Double = 1) -> BadgeUniverseEvidence {
        .init(series: "", date: date(day), value: value, sourceID: "\(day)")
    }
    private func scores(_ observations: [BadgeUniverseHealthAggregation.ScoreObservation]) -> [BadgeUniverseEvidence] {
        BadgeUniverseHealthAggregation.scores(observations, now: date(40), calendar: calendar)
    }
    private func observation(_ day: Int, hour: Int = 8, value: Double?, family: String = "condition") -> BadgeUniverseHealthAggregation.ScoreObservation {
        .init(date: date(day, hour: hour), updatedAt: date(day, hour: hour),
              scores: value.map { [family: $0] } ?? [:], sourceID: "\(day)-\(hour)")
    }

    @Test("Daily observations never select a later maximum or fill a missing component")
    func fixedObservation() {
        let result = scores([observation(1, value: 30), observation(1, hour: 20, value: 100),
                             observation(2, value: nil), observation(2, hour: 20, value: 90)])
        #expect(result.filter { $0.series == "condition.score" }.map(\.value) == [30])
        #expect(!result.contains { $0.series == "condition.solid-days" })
    }

    @Test("Invalid scores and open local dates cannot create daily awards")
    func missingInvalidAndOpenDate() {
        let result = scores([observation(1, value: .nan), observation(2, value: -1),
                             observation(3, value: 101), observation(40, value: 90)])
        #expect(result.isEmpty)
    }

    @Test("Streaks stop at missing local dates and duplicate hours count once")
    func streakAndDuplicates() {
        let result = scores([observation(1, value: 80), observation(1, hour: 12, value: 90),
                             observation(2, value: 80), observation(4, value: 80)])
        #expect(result.filter { $0.series == "condition.check-streak" }.map(\.value) == [1, 2, 1])
        #expect(result.filter { $0.series == "condition.valid-days" }.last?.value == 3)
    }

    @Test("Rolling means enforce six of seven and twenty-three of twenty-eight real dates")
    func rollingCoverage() {
        let result = scores((1...23).map { observation($0, value: 80) })
        #expect(result.first { $0.series == "condition.avg7" }?.date == date(6))
        #expect(result.first { $0.series == "condition.avg28" }?.date == date(23))
        #expect(result.filter { $0.series == "condition.avg28" }.map(\.value) == [80])
        let sparse = scores([1, 2, 3, 4, 5, 30].map { observation($0, value: 90) })
        #expect(!sparse.contains { $0.series == "condition.avg7" })
    }

    @Test("Annual counts reset on the calendar year boundary")
    func annualReset() {
        let result = BadgeUniverseHealthAggregation.countDays([point(30), point(31), point(32), point(33)],
            series: "annual.wellness", calendar: calendar, annual: true)
        #expect(result.map(\.value) == [1, 2, 1, 2])
    }

    @Test("Weekly measurement counts deduplicate records in the same week")
    func weeklyDeduplication() {
        let result = BadgeUniverseHealthAggregation.countDays([point(1), point(1), point(2), point(8)],
            series: "body.weight.weeks", calendar: calendar, weekly: true)
        #expect(result.map(\.value) == [1, 2])
    }

    @Test("Historical water goals require a goal on that date and resolved intake")
    func historicalGoals() {
        var ledger = IntakeLedger()
        let early = IntakeRecord(kind: .water, amount: 500, consumedAt: date(1), source: .phone)
        let later = IntakeRecord(kind: .water, amount: 500, consumedAt: date(3), source: .phone)
        let pending = IntakeRecord(kind: .water, amount: 500, consumedAt: date(4), source: .watch, inclusion: .pending)
        ledger.records = [early.id: early, later.id: later, pending.id: pending]
        ledger.goalChanges = [.init(date: date(2), goals: .init(water: 500, caffeine: nil))]
        let result = BadgeUniverseHealthAggregation.intake(ledger, now: date(10), calendar: calendar)
        #expect(result.filter { $0.series == "life.water-log" }.last?.value == 2)
        #expect(result.filter { $0.series == "life.water-goal" }.map(\.date) == [date(3)])
    }

    @Test("Mindfulness overlapping sources contribute union minutes and distinct annual days")
    func mindfulOverlap() {
        let start = date(1)
        let result = BadgeUniverseHealthAggregation.mindfulness([
            .init(start: start, duration: 600), .init(start: start.addingTimeInterval(300), duration: 600)
        ], now: date(2), calendar: calendar)
        #expect(result.last { $0.series == "life.mindful-total" }?.value == 15)
        #expect(result.last { $0.series == "life.mindful-days" }?.value == 1)
        #expect(result.last { $0.series == "annual.mindful" }?.value == 1)
    }

    @Test("Coverage uses a rolling window, not lifetime count")
    func coverageWindow() {
        let result = BadgeUniverseHealthAggregation.coverage([point(1), point(1), point(2), point(29)],
            series: "wellness.coverage.sleep", calendar: calendar)
        #expect(result.map(\.value) == [1, 2, 2])
    }

    @Test("Four-pillar completion requires every actual score on the same date")
    func fourPillars() {
        let complete = BadgeUniverseHealthAggregation.ScoreObservation(date: date(1), updatedAt: date(1),
            scores: ["sleep": 70, "condition": 60, "readiness": 50, "wellness": 80], sourceID: "complete")
        let result = scores([complete, observation(2, value: 90)])
        #expect(result.filter { $0.series == "mix.four-pillars" }.map(\.value) == [1])
    }
    private func stagedNight(_ day: Int) -> [SleepStage] {
        let start = date(day, hour: 0)
        let parts: [(SleepStage.Stage, Double, Double)] = [(.core, 0, 4), (.deep, 4, 5), (.awake, 5, 5.5), (.rem, 5.5, 7.5)]
        return parts.map { stage, from, to in
            SleepStage(stage: stage, duration: (to - from) * 3600,
                       startDate: start.addingTimeInterval(from * 3600), endDate: start.addingTimeInterval(to * 3600))
        }
    }

    @Test("Historical sleep uses only the primary episode and preserves measured awakening")
    func primarySleep() {
        let night = stagedNight(1)
        let nap = SleepStage(stage: .core, duration: 1800, startDate: date(1, hour: 14),
                             endDate: date(1, hour: 14).addingTimeInterval(1800))
        let result = BadgeUniverseHealthAggregation.sleep([.init(day: date(1), stages: night + [nap], isComplete: true)],
                                                          now: date(3), calendar: calendar)
        #expect(result.scores.count == 1)
        #expect(result.evidence.contains { $0.series == "sleep.stages-data" })
        let efficiency = result.evidence.first { $0.series == "sleep.efficiency" }?.value
        #expect(efficiency.map { abs($0 - 100 * 7 / 7.5) < 0.001 } == true)
    }

    @Test("Missing sleep stages, measurement gaps and access truncation never produce a raw score")
    func incompleteSleep() {
        let full = stagedNight(1)
        let unspecified = full.map { SleepStage(stage: .unspecified, duration: $0.duration, startDate: $0.startDate, endDate: $0.endDate) }
        for (stages, complete) in [(unspecified, true), (Array(full.prefix(1)), true),
                                  (full.filter { $0.stage != .awake }, true), (full, false)] {
            let result = BadgeUniverseHealthAggregation.sleep([.init(day: date(1), stages: stages, isComplete: complete)],
                                                              now: date(3), calendar: calendar)
            #expect(result.scores.isEmpty)
        }
        let gapped = BadgeUniverseHealthAggregation.sleep([
            .init(day: date(1), stages: full.filter { $0.stage != .awake }, isComplete: true)
        ], now: date(3), calendar: calendar)
        #expect(!gapped.evidence.contains { $0.series == "sleep.efficiency" })
    }

    @Test("A recorded sleep score takes precedence over recomputed raw-stage fallback")
    func recordedSleepWins() {
        let fallback = observation(1, value: 99, family: "sleep")
        let recorded = observation(1, value: 42, family: "sleep")
        let result = BadgeUniverseHealthAggregation.scores([recorded], sleepFallback: [fallback], now: date(3), calendar: calendar)
        #expect(result.first { $0.series == "sleep.score" }?.value == 42)
        let missing = BadgeUniverseHealthAggregation.scores([observation(1, value: 80)], sleepFallback: [fallback], now: date(3), calendar: calendar)
        #expect(missing.first { $0.series == "sleep.score" }?.value == 99)
        #expect(missing.first { $0.series == "condition.score" }?.value == 80)
    }

    @Test("Regularity requires fourteen complete primary nights within twenty-eight days")
    func regularityConfidence() {
        let observations = (1...14).map {
            BadgeUniverseHealthAggregation.SleepObservation(day: date($0), stages: stagedNight($0), isComplete: true)
        }
        let insufficient = BadgeUniverseHealthAggregation.sleep(Array(observations.prefix(13)), now: date(20), calendar: calendar)
        #expect(!insufficient.evidence.contains { $0.series == "sleep.regularity" })
        let enough = BadgeUniverseHealthAggregation.sleep(observations, now: date(20), calendar: calendar)
        #expect(enough.evidence.filter { $0.series == "sleep.regularity" }.map(\.value) == [100])
        #expect(enough.evidence.first { $0.series == "sleep.regularity-days" }?.value == 1)
    }

    @Test("Shared sleep replay retains awake stages and flags a clipped read boundary")
    func sleepReplayBoundary() throws {
        let samples = stagedNight(1).map { stage in
            let value: HKCategoryValueSleepAnalysis
            switch stage.stage {
            case .core: value = .asleepCore
            case .deep: value = .asleepDeep
            case .rem: value = .asleepREM
            case .awake: value = .awake
            case .unspecified: value = .asleepUnspecified
            }
            return HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: value.rawValue,
                                    start: stage.startDate, end: stage.endDate)
        }
        let service = SleepQueryService(manager: .shared)
        let start = date(1, hour: 0)
        let end = date(2, hour: 0)
        let full = try service.sourceStageDays(from: samples, start: start, end: end, calendar: calendar)
        let legacy = try service.vitalSourceDays(from: samples, start: start, end: end, calendar: calendar)
        #expect(full.map(\.source) == legacy)
        #expect(full.first?.isComplete == true)
        #expect(full.first?.stages.contains { $0.stage == .awake } == true)
        let clipped = try service.sourceStageDays(from: samples, start: start, end: end,
                                                  calendar: calendar, limitedStart: date(1, hour: 2))
        #expect(clipped.first?.isComplete == false)
        let derived = BadgeUniverseHealthAggregation.sleep(clipped.map {
            .init(day: $0.source.day, stages: $0.stages, isComplete: $0.isComplete)
        }, now: date(3), calendar: calendar)
        #expect(derived.scores.isEmpty)
    }

}
