import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite @MainActor
struct TodayHistoryTests {
    @Test func unlinkedAppCardioAppearsOnceWhileManualRecordsRemain() {
        let date = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let run = ExerciseRecord(date: date, exerciseType: WorkoutActivityType.running.rawValue,
                                 duration: 1_800)
        let manualStrength = ExerciseRecord(date: date, exerciseType: "Bench Press", duration: 900)
        let custom = ExerciseRecord(date: date, exerciseType: "Custom Session", duration: 600)
        let deleted = ExerciseRecord(date: date, exerciseType: "Deleted Session", duration: 600)
        let workout = WorkoutSummary(id: UUID().uuidString, type: "Running", activityType: .running,
                                     duration: 1_800, calories: 200, distance: 5_000, date: date,
                                     isFromThisApp: true)

        let visible = TodayHistory.visibleLocalRecords(
            [run, manualStrength, custom, deleted], external: [workout],
            tombstones: ["record-" + deleted.id.uuidString]
        )
        #expect(Set(visible.map(\.id)) == Set([manualStrength.id, custom.id]))
    }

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
        #expect(model.isHistoricalSnapshot)
    }

    @Test func historicalConditionHistoryUsesHalfOpenBoundsAndNewestDuplicate() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let interval = try #require(calendar.dateInterval(of: .day, for: day))
        #expect(interval.duration == 25 * 3600)
        let container = try ModelContainer(
            for: HourlyScoreSnapshot.self,
            configurations: ModelConfiguration("TodayHistory-\(UUID().uuidString)",
                                               isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let recordedTime = interval.start.addingTimeInterval(90 * 60)
        let older = HourlyScoreSnapshot(date: recordedTime, conditionScore: 30)
        older.createdAt = recordedTime
        let newer = HourlyScoreSnapshot(date: recordedTime, conditionScore: 0)
        newer.createdAt = recordedTime.addingTimeInterval(1)
        context.insert(HourlyScoreSnapshot(date: interval.start.addingTimeInterval(-1), conditionScore: 10))
        context.insert(newer)
        context.insert(older)
        context.insert(HourlyScoreSnapshot(date: interval.end.addingTimeInterval(-1), conditionScore: 100))
        context.insert(HourlyScoreSnapshot(date: interval.end, conditionScore: 90))
        try context.save()

        let history = try await ScoreRefreshService(modelContainer: container)
            .fetchConditionHistory(from: interval.start, to: interval.end)
        #expect(history.count == 2)
        #expect(history.map { $0.date } == [recordedTime, interval.end.addingTimeInterval(-1)])
        #expect(history.map { $0.score } == [0, 100])
    }

    @Test(arguments: TimePeriod.allCases)
    func historicalConditionDetailUsesOnlyRecordedPoints(period: TimePeriod) async throws {
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: .now))
        let interval = try #require(Calendar.current.dateInterval(of: .day, for: yesterday))
        let score = ConditionScore(score: 73, date: interval.start.addingTimeInterval(3600))
        let container = try ModelContainer(
            for: HourlyScoreSnapshot.self,
            configurations: ModelConfiguration("ConditionHistory-\(UUID().uuidString)",
                                               isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let recordedTime = interval.start.addingTimeInterval(2 * 3600)
        let context = ModelContext(container)
        context.insert(HourlyScoreSnapshot(date: recordedTime, conditionScore: 40))
        context.insert(HourlyScoreSnapshot(date: interval.end, conditionScore: 99))
        try context.save()
        let model = ConditionScoreDetailViewModel(
            scoreRefreshService: ScoreRefreshService(modelContainer: container),
            initialPeriod: period, historicalDay: yesterday
        )
        model.configure(score: score)
        await model.loadData()
        #expect(model.isHistoricalSnapshot)
        #expect(model.chartData.map { $0.date } == [recordedTime])
        #expect(model.chartData.map { $0.value } == [40])
        #expect(model.hrvTrend.isEmpty && model.rhrTrend.isEmpty)
        #expect(model.limitedHistoryStartDate == nil)
    }
}
