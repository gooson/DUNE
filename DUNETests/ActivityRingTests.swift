import Foundation
import Testing
@testable import DUNE

struct ActivityRingTests {
    @Test func ringQueryChangesWhenReadAccessBecomesAvailable() {
        let before = BadgeUniverseModel.RingQuery(day: date(0), canRead: false)
        let after = BadgeUniverseModel.RingQuery(day: date(0), canRead: true)
        #expect(before != after)
        #expect(after != BadgeUniverseModel.RingQuery(day: date(1), canRead: true))
    }

    @Test func emptyHistoryDiffersFromMissingToday() {
        let empty = ActivityRingHistory([], now: date(1), calendar: calendar)
        let past = ActivityRingHistory([day(0)], now: date(1), calendar: calendar)
        guard case .empty = BadgeUniverseModel.RingState(history: empty),
              case .records(let retained) = BadgeUniverseModel.RingState(history: past) else {
            Issue.record("Expected a setup state only for empty history")
            return
        }
        #expect(retained.days[retained.today] == nil)
        #expect(retained.days[date(0)] != nil)
    }

    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return value
    }()

    private func date(_ offset: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: 5 + offset))!
    }

    private func day(_ offset: Int, paused: Bool = false, stand: Double? = 12) -> ActivityRingDay {
        let target = offset < 4 ? 450.0 : 550.0
        return .init(day: date(offset), moveInMinutes: false, paused: paused,
                     move: .init(target, target), exercise: .init(30, 30), stand: .init(12, stand))
    }

    @Test func firstCrossingsUseRecordedGoalsAndCalendarDays() {
        let records = (0..<50).map { day($0) }
        let history = ActivityRingHistory(records.reversed() + [day(1), day(60)], now: date(49), calendar: calendar)
        let definitions = BadgeUniverseCatalog.shared.definitions.filter(\.isActivityRing)
        #expect(definitions.count == 6)
        let result = BadgeUniverseEvaluator.evaluate(definitions: definitions, evidence: history.evidence(for: definitions),
                                                     now: date(49), calendar: calendar)
        for badge in definitions {
            #expect(result.awards[badge.id]?.earnedAt == date(Int(badge.threshold) - 1))
        }
        #expect(result.best[ActivityRingHistory.cumulative]?.value == 50)
        #expect(history.month(containing: date(0)).count == 31)
    }

    @Test func incompletePausedAmbiguousAndMissingBreakStreak() {
        var records = (0...12).map { day($0) }
        records[3] = day(3, paused: true)
        records[6] = day(6, stand: nil)
        records.append(day(9, stand: 14))
        records.remove(at: 11)
        let history = ActivityRingHistory(records, now: date(12), calendar: calendar)
        let points = history.evidence(for: BadgeUniverseCatalog.shared.definitions)
        #expect(points.filter { $0.series == ActivityRingHistory.cumulative }.map(\.value).max() == 9)
        #expect(points.filter { $0.series == ActivityRingHistory.streak }.map(\.value).max() == 3)
        #expect(ActivityRingDay.Reading(-1, 1) == nil)
        #expect(ActivityRingDay.Reading(.nan, 1) == nil)
        #expect(ActivityRingDay.Reading(1, 0) == nil)
    }

    @Test func midnightTransitionAndNearGoalDisplay() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        let dates = try (4...10).map { day in
            try #require(local.date(from: .init(year: 2026, month: 9, day: day)))
        }
        let days = dates.map { date in
            ActivityRingDay(day: date, moveInMinutes: true, paused: false,
                            move: .init(40, 40), exercise: .init(30, 30), stand: .init(12, 12))
        }
        let history = ActivityRingHistory(days, now: dates[6], calendar: local)
        let evidence = history.evidence(for: BadgeUniverseCatalog.shared.definitions)
        #expect(evidence.first { $0.series == ActivityRingHistory.streak }?.value == 7)
        #expect(history.month(containing: dates[0]).allSatisfy { local.startOfDay(for: $0) == $0 })
        #expect(ActivityRingDay.Reading(99.99, 100)?.displayFraction == 0.99)
        #expect(ActivityRingDay.Reading(100, 100)?.displayFraction == 1)
        #expect(ActivityRingDay.Reading(.greatestFiniteMagnitude, .leastNonzeroMagnitude) == nil)
    }

    @Test func partialRefreshPreservesUnrelatedBestAndEarliestAward() async throws {
        let store = BadgeUniverseStore(url: nil)
        let definitions = BadgeUniverseCatalog.shared.definitions
        let steps = BadgeUniverseEvidence(series: "sport.running.sessions", date: date(0), value: 2, sourceID: "run")
        _ = try await store.update(definitions: definitions, evidence: [steps], now: date(10), calendar: calendar)
        let history = ActivityRingHistory([day(1), day(2)], now: date(10), calendar: calendar)
        _ = try await store.update(definitions: definitions, evidence: [], now: date(10), calendar: calendar,
                                   ringHistory: history, ringsOnly: true)
        let restored = try await store.load()
        #expect(restored.best[steps.series] == steps)
        #expect(restored.awards["activity.rings.1"]?.earnedAt == date(1))
        let replay = try await store.update(definitions: definitions, evidence: [steps], now: date(10), calendar: calendar)
        #expect(replay.best[ActivityRingHistory.cumulative]?.value == 2)
        #expect(replay.awards["activity.rings.1"]?.earnedAt == date(1))
    }
}
