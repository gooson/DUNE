import Foundation
import Testing
@testable import DUNE

private enum WeeklyStatsViewModelTestError: Error {
    case failed
}

private struct MockWeeklyStatsWorkoutService: WorkoutQuerying {
    var workouts: [WorkoutSummary] = []
    var shouldThrow = false

    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] {
        if shouldThrow { throw WeeklyStatsViewModelTestError.failed }
        return workouts
    }

    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        if shouldThrow { throw WeeklyStatsViewModelTestError.failed }
        return workouts
    }
}

private struct RangeFilteringWeeklyStatsWorkoutService: WorkoutQuerying {
    let workouts: [WorkoutSummary]

    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] { workouts }
    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        workouts.filter { $0.date >= start && $0.date <= end }
    }
}

private actor SequencedWeeklyStatsWorkoutService: WorkoutQuerying {
    private let firstWorkouts: [WorkoutSummary]
    private let secondWorkouts: [WorkoutSummary]
    private var fetchCount = 0
    private var didStartFirstFetch = false
    private var fetchStartedContinuation: CheckedContinuation<Void, Never>?
    private var fetchReleaseContinuation: CheckedContinuation<Void, Never>?

    init(firstWorkouts: [WorkoutSummary], secondWorkouts: [WorkoutSummary]) {
        self.firstWorkouts = firstWorkouts
        self.secondWorkouts = secondWorkouts
    }

    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] { [] }

    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        fetchCount += 1
        if fetchCount == 1 {
            didStartFirstFetch = true
            fetchStartedContinuation?.resume()
            fetchStartedContinuation = nil
            await withCheckedContinuation { continuation in
                fetchReleaseContinuation = continuation
            }
            return firstWorkouts
        }
        return secondWorkouts
    }

    func waitUntilFirstFetchStarts() async {
        if didStartFirstFetch { return }
        await withCheckedContinuation { continuation in
            fetchStartedContinuation = continuation
        }
    }

    func resumeFirstFetch() {
        fetchReleaseContinuation?.resume()
        fetchReleaseContinuation = nil
    }
}

@Suite("WeeklyStatsDetailViewModel")
@MainActor
struct WeeklyStatsDetailViewModelTests {
    private let calendar = Calendar.current

    private func day(_ daysAgo: Int) -> Date {
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
    }

    private func makeWorkout(id: String, daysAgo: Int, minutes: Double) -> WorkoutSummary {
        WorkoutSummary(
            id: id,
            type: WorkoutActivityType.running.typeName,
            activityType: .running,
            duration: minutes * 60,
            calories: minutes * 7,
            distance: minutes * 90,
            date: day(daysAgo)
        )
    }

    private func makeManual(daysAgo: Int, minutes: Double) -> ManualExerciseSnapshot {
        ManualExerciseSnapshot(
            date: day(daysAgo),
            exerciseType: "Manual Squat",
            categoryRawValue: ActivityCategory.strength.rawValue,
            equipmentRawValue: Equipment.barbell.rawValue,
            duration: minutes * 60,
            calories: minutes * 5,
            totalVolume: 1_000
        )
    }

    @Test("Period share contains only the selected daily window and compares its preceding window")
    func periodShareUsesVisibleHistory() throws {
        let start = day(13)
        let points = (0..<14).map { index in
            DailyVolumePoint(date: calendar.date(byAdding: .day, value: index, to: start)!, segments: [
                .init(typeKey: "running", duration: index < 7 ? 300 : 600)
            ])
        }
        let snapshot = try #require(ActivityDailyHistoryShare.make(
            title: "History", metric: "Duration", unit: "min", period: .week,
            start: points[7].date, dailyBreakdown: points, isComplete: true,
            value: { $0.totalDuration / 60 }
        ))
        #expect(snapshot.series.first?.points.map(\.date) == points.suffix(7).map(\.date))
        #expect(snapshot.series.first?.points.map(\.value) == Array(repeating: 10, count: 7))
        #expect(snapshot.comparison != nil)
    }

    @Test("Period share preserves recorded zeroes only when the source is complete")
    func periodShareDoesNotInventDays() throws {
        let start = day(6)
        let points = (0..<7).map { index in
            DailyVolumePoint(date: calendar.date(byAdding: .day, value: index, to: start)!,
                             segments: index == 4 ? [.init(typeKey: "running", duration: 1_200)] : [])
        }
        let complete = try #require(ActivityDailyHistoryShare.make(
            title: "History", metric: "Duration", unit: "min", period: .week,
            start: start, dailyBreakdown: points, isComplete: true,
            value: { $0.totalDuration / 60 }
        ))
        let partial = try #require(ActivityDailyHistoryShare.make(
            title: "History", metric: "Duration", unit: "min", period: .week,
            start: start, dailyBreakdown: points, isComplete: false,
            value: { $0.totalDuration / 60 }
        ))
        #expect(complete.series.first?.points.count == 7)
        #expect(partial.series.first?.points.map(\.date) == [points[4].date])
        #expect(partial.comparison == nil)
        #expect(partial.notice != nil)
    }

    @Test("loadData builds comparison and summary stats")
    func loadDataBuildsStats() async {
        let service = MockWeeklyStatsWorkoutService(workouts: [
            makeWorkout(id: "w1", daysAgo: 0, minutes: 30),
            makeWorkout(id: "w2", daysAgo: 2, minutes: 40),
        ])
        let vm = WeeklyStatsDetailViewModel(workoutService: service)

        await vm.loadData(manualSnapshots: [makeManual(daysAgo: 1, minutes: 20)])

        #expect(vm.comparison != nil)
        #expect(vm.summaryStats.count == 5)
        #expect(vm.summaryStats.contains { $0.id == "sessions" })
        #expect(vm.isLoading == false)
        #expect(vm.errorMessage == nil)
        #expect(vm.isWorkoutHistoryComplete)
    }

    @Test("loadData falls back to manual snapshots when workout fetch fails")
    func loadDataFallsBackToManualSnapshotsWhenWorkoutFetchFails() async {
        let vm = WeeklyStatsDetailViewModel(
            workoutService: MockWeeklyStatsWorkoutService(shouldThrow: true)
        )

        await vm.loadData(manualSnapshots: [makeManual(daysAgo: 1, minutes: 20)])

        #expect(vm.comparison != nil)
        #expect(vm.chartDailyBreakdown.count == 28)
        #expect(!vm.isWorkoutHistoryComplete)
        #expect(vm.summaryStats.count == 5)
        #expect(vm.errorMessage == nil)
    }

    @Test("loadData builds scrollable chart history for this week")
    func loadDataBuildsChartHistory() async {
        let vm = WeeklyStatsDetailViewModel(workoutService: MockWeeklyStatsWorkoutService())

        await vm.loadData(manualSnapshots: [])

        let today = calendar.startOfDay(for: Date())
        let expectedStart = calendar.date(byAdding: .day, value: -27, to: today) ?? today

        #expect(vm.chartDailyBreakdown.count == 28)
        #expect(vm.chartDailyBreakdown.first?.date == expectedStart)
        #expect(vm.chartDailyBreakdown.last?.date == today)
    }

    @Test("lastWeek chart history anchors to the selected week end date")
    func lastWeekHistoryAnchorsToSelectedWeek() async {
        let vm = WeeklyStatsDetailViewModel(workoutService: MockWeeklyStatsWorkoutService())
        vm.selectedPeriod = .lastWeek

        await vm.loadData(manualSnapshots: [])

        let expectedEnd = calendar.startOfDay(for: vm.selectedPeriod.dateRange.end)
        let expectedStart = calendar.date(byAdding: .day, value: -27, to: expectedEnd) ?? expectedEnd

        #expect(vm.chartDailyBreakdown.count == 28)
        #expect(vm.chartDailyBreakdown.first?.date == expectedStart)
        #expect(vm.chartDailyBreakdown.last?.date == expectedEnd)
    }

    @Test("monthly comparison includes the first previous day without extending chart history")
    func monthlyComparisonIncludesOldestPreviousDay() async throws {
        let today = try #require(calendar.date(from: DateComponents(year: 2025, month: 6, day: 15, hour: 12)))
        let startOfToday = calendar.startOfDay(for: today)
        let oldest = try #require(calendar.date(byAdding: .day, value: -60, to: startOfToday))
        let beforeOldest = try #require(calendar.date(byAdding: .day, value: -61, to: startOfToday))
        let workout = WorkoutSummary(
            id: "boundary", type: WorkoutActivityType.running.typeName, activityType: .running,
            duration: 1_800, calories: 210, distance: 2_700, date: oldest
        )
        let excluded = WorkoutSummary(
            id: "outside", type: WorkoutActivityType.running.typeName, activityType: .running,
            duration: 3_600, calories: 420, distance: 5_400, date: beforeOldest
        )
        let manual = ManualExerciseSnapshot(
            date: oldest, exerciseType: "Manual Squat", categoryRawValue: ActivityCategory.strength.rawValue,
            equipmentRawValue: Equipment.barbell.rawValue, duration: 1_200, calories: 100, totalVolume: 1_000
        )
        let vm = WeeklyStatsDetailViewModel(workoutService: RangeFilteringWeeklyStatsWorkoutService(workouts: [workout, excluded]))
        vm.selectedPeriod = .thisMonth

        await vm.loadData(manualSnapshots: [manual], referenceDate: today)

        let previous = try #require(vm.comparison?.previous)
        #expect(previous.totalSessions == 2)
        #expect(previous.totalDuration == 3_000)
        #expect(previous.totalCalories == 310)
        #expect(previous.exerciseTypes.compactMap(\.totalVolume).reduce(0, +) == 1_000)
        #expect(vm.chartDailyBreakdown.count == 60)
        #expect(vm.chartDailyBreakdown.first?.date == calendar.date(byAdding: .day, value: -59, to: startOfToday))
    }

    @Test("Changing selectedPeriod clears cached state")
    func selectedPeriodReset() {
        let vm = WeeklyStatsDetailViewModel(workoutService: MockWeeklyStatsWorkoutService())

        vm.chartDailyBreakdown = [DailyVolumePoint(date: Date(), segments: [])]
        vm.summaryStats = [.activeDays(value: "3")]
        vm.selectedPeriod = .thisMonth

        #expect(vm.comparison == nil)
        #expect(vm.chartDailyBreakdown.isEmpty)
        #expect(vm.summaryStats.isEmpty)
        #expect(vm.isLoading == false)
    }

    @Test("Service failure sets user-facing error")
    func loadFailure() async {
        let vm = WeeklyStatsDetailViewModel(
            workoutService: MockWeeklyStatsWorkoutService(shouldThrow: true)
        )

        await vm.loadData(manualSnapshots: [])

        #expect(vm.errorMessage != nil)
        #expect(vm.summaryStats.isEmpty)
        #expect(vm.isLoading == false)
    }

    @Test("newer period load keeps stale older response from overwriting chart history")
    func newerPeriodLoadWinsOverOlderResponse() async {
        let service = SequencedWeeklyStatsWorkoutService(
            firstWorkouts: [makeWorkout(id: "w1", daysAgo: 0, minutes: 30)],
            secondWorkouts: []
        )
        let vm = WeeklyStatsDetailViewModel(workoutService: service)

        let firstTask = Task {
            await vm.loadData(manualSnapshots: [])
        }

        await service.waitUntilFirstFetchStarts()
        vm.selectedPeriod = .thisMonth
        await vm.loadData(manualSnapshots: [])

        #expect(vm.chartDailyBreakdown.count == 60)

        await service.resumeFirstFetch()
        await firstTask.value

        #expect(vm.chartDailyBreakdown.count == 60)
        #expect(vm.isLoading == false)
    }

    @Test("chartDailyBreakdown carries totalVolume from manual records")
    func chartDailyBreakdownCarriesTotalVolume() async {
        let vm = WeeklyStatsDetailViewModel(workoutService: MockWeeklyStatsWorkoutService())

        let manual = makeManual(daysAgo: 1, minutes: 20) // totalVolume = 1_000
        await vm.loadData(manualSnapshots: [manual])

        let manualDay = calendar.startOfDay(for: day(1))
        let point = vm.chartDailyBreakdown.first { $0.date == manualDay }
        #expect(point != nil)
        #expect(point?.totalVolume == 1_000)

        let emptyDay = vm.chartDailyBreakdown.first { $0.date == calendar.startOfDay(for: day(3)) }
        #expect(emptyDay?.totalVolume == 0)
    }
}
