import Foundation
import Testing
@testable import DUNE

@Suite @MainActor
struct TodayHistoryTests {
    @Test(arguments: [(3, 8, 23), (11, 1, 25)])
    func localDayKeepsZeroAndExcludesNextMidnight(_ example: (Int, Int, Int)) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: example.0, day: example.1)))
        let interval = try #require(calendar.dateInterval(of: .day, for: date))
        #expect(interval.duration == Double(example.2) * 3600)
        var history = TodayHistory()
        #expect(!history.hasRecords(on: interval.start))
        let lastSecond = interval.end.addingTimeInterval(-1)
        history.includeScore(0, at: lastSecond, in: interval, calendar: calendar)
        history.includeScore(70, at: interval.start, in: interval, calendar: calendar)
        history.includeScore(99, at: interval.end, in: interval, calendar: calendar)
        history.includeScore(.nan, at: lastSecond, in: interval, calendar: calendar)
        #expect(history.scores[date]?.score == 0)
        #expect(history.scores[date]?.date == lastSecond)
        #expect(history.hasRecords(on: date))
        #expect(!history.hasRecords(on: interval.end))
    }

    @Test func historicalDetailUsesCivilDayAndSnapshotTime() throws {
        let calendar = Calendar.current
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: Date.now))
        let interval = try #require(calendar.dateInterval(of: .day, for: yesterday))
        let score = ConditionScore(score: 0, date: interval.start.addingTimeInterval(3600))
        let model = ConditionScoreDetailViewModel(initialPeriod: .day, historicalDay: yesterday)
        model.configure(score: score)
        #expect(model.scrollPosition == interval.start)
        #expect(model.scrollDomain == interval.start...interval.end)
        #expect(model.currentScore?.date == score.date)
        #expect(!model.canStepForward && !model.canStepBackward)
    }
}
