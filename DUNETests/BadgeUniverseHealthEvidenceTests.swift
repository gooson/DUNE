import Foundation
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
}
