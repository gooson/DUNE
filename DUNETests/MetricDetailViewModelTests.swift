import Testing
import Foundation
@testable import DUNE

// MARK: - Mock Services for MetricDetailViewModel

private struct StubHRVService: HRVQuerying {
    var hrvCollection: [(date: Date, average: Double)] = []
    var rhrCollection: [(date: Date, min: Double, max: Double, average: Double)] = []

    func fetchHRVSamples(days: Int) async throws -> [HRVSample] { [] }
    func fetchRestingHeartRate(for date: Date) async throws -> Double? { nil }
    func fetchLatestRestingHeartRate(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchHRVCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, average: Double)] { hrvCollection }
    func fetchRHRCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, min: Double, max: Double, average: Double)] { rhrCollection }
}

private actor SequencedMetricHRVService: HRVQuerying {
    private let firstCollection: [(date: Date, average: Double)]
    private let secondCollection: [(date: Date, average: Double)]
    private var collectionFetchCount = 0
    private var didStartFirstFetch = false
    private var fetchStartedContinuation: CheckedContinuation<Void, Never>?
    private var fetchReleaseContinuation: CheckedContinuation<Void, Never>?

    init(
        firstCollection: [(date: Date, average: Double)],
        secondCollection: [(date: Date, average: Double)]
    ) {
        self.firstCollection = firstCollection
        self.secondCollection = secondCollection
    }

    func fetchHRVSamples(days: Int) async throws -> [HRVSample] { [] }
    func fetchRestingHeartRate(for date: Date) async throws -> Double? { nil }
    func fetchLatestRestingHeartRate(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }

    func fetchHRVCollection(
        start: Date,
        end: Date,
        interval: DateComponents
    ) async throws -> [(date: Date, average: Double)] {
        collectionFetchCount += 1
        if collectionFetchCount == 1 {
            didStartFirstFetch = true
            fetchStartedContinuation?.resume()
            fetchStartedContinuation = nil
            await withCheckedContinuation { continuation in
                fetchReleaseContinuation = continuation
            }
            return firstCollection
        }
        return secondCollection
    }

    func fetchRHRCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, min: Double, max: Double, average: Double)] { [] }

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

private struct StubSleepService: SleepQuerying {
    var dailySleep: [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] = []
    var todayStages: [SleepStage] = []
    var stagesByDay: [String: [SleepStage]] = [:]

    func fetchSleepStages(for date: Date) async throws -> [SleepStage] {
        stagesByDay[Self.dayKey(for: date)] ?? todayStages
    }
    func fetchLatestSleepStages(withinDays days: Int) async throws -> (stages: [SleepStage], date: Date)? { nil }
    func fetchDailySleepDurations(start: Date, end: Date) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] { dailySleep }
    func fetchLastNightSleepSummary(for date: Date) async throws -> SleepSummary? { nil }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        calendar.startOfDay(for: date).ISO8601Format()
    }
}

private struct StubStepsService: StepsQuerying {
    var stepsCollection: [(date: Date, sum: Double)] = []

    func fetchSteps(for date: Date) async throws -> Double? { nil }
    func fetchLatestSteps(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchStepsCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, sum: Double)] { stepsCollection }
}

private struct StubWorkoutService: WorkoutQuerying {
    var workouts: [WorkoutSummary] = []

    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] { workouts }
    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] { workouts }
}

private struct StubBodyService: BodyCompositionQuerying {
    var weightSamples: [BodyCompositionSample] = []
    var bmiSamples: [BodyCompositionSample] = []

    func fetchWeight(days: Int) async throws -> [BodyCompositionSample] { weightSamples }
    func fetchBodyFat(days: Int) async throws -> [BodyCompositionSample] { [] }
    func fetchLeanBodyMass(days: Int) async throws -> [BodyCompositionSample] { [] }
    func fetchWeight(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        weightSamples.filter { $0.date >= start && $0.date <= end }
    }
    func fetchLatestWeight(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchBMI(for date: Date) async throws -> Double? { nil }
    func fetchLatestBMI(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchBMI(start: Date, end: Date) async throws -> [BodyCompositionSample] { bmiSamples }
    func fetchBodyFat(start: Date, end: Date) async throws -> [BodyCompositionSample] { [] }
    func fetchLeanBodyMass(start: Date, end: Date) async throws -> [BodyCompositionSample] { [] }
    func fetchLatestBodyFat(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchLatestLeanBodyMass(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
}

private actor StubHeartRateService: HeartRateQuerying {
    var historySamples: [VitalSample] = []
    private(set) var requestedIntervals: [DateComponents] = []
    private(set) var cancellationAtResume: [Bool] = []
    private var suspendNext = false
    private var release: CheckedContinuation<Void, Never>?
    func suspendNextFetch() { suspendNext = true }
    func isSuspended() -> Bool { release != nil }
    func resumeFetch() { release?.resume(); release = nil }


    init(historySamples: [VitalSample] = []) {
        self.historySamples = historySamples
    }

    func fetchHeartRateSamples(forWorkoutID workoutID: String) async throws -> [HeartRateSample] { [] }
    func fetchHeartRateSummary(forWorkoutID workoutID: String) async throws -> HeartRateSummary {
        HeartRateSummary(average: 0, max: 0, min: 0, samples: [])
    }
    func fetchLatestHeartRate(withinDays days: Int) async throws -> VitalSample? { nil }
    func fetchHeartRateHistory(days: Int) async throws -> [VitalSample] { historySamples }
    func fetchHeartRateHistory(start: Date, end: Date) async throws -> [VitalSample] { historySamples }
    func fetchHeartRateHistory(start: Date, end: Date, interval: DateComponents) async throws -> [VitalSample] {
        requestedIntervals.append(interval)
        if suspendNext {
            suspendNext = false
            await withCheckedContinuation { release = $0 }
        }
        cancellationAtResume.append(Task.isCancelled)
        return historySamples
    }
    func fetchHeartRateZones(forWorkoutID workoutID: String, maxHR: Double) async throws -> [HeartRateZone] { [] }
    func fetchHeartRateRecovery(forWorkoutID workoutID: String) async throws -> HeartRateRecovery? { nil }
}

// MARK: - Tests

@Suite("MetricDetailViewModel")
@MainActor
struct MetricDetailViewModelTests {

    private let calendar = Calendar.current

    private func waitForAutomaticReload(of viewModel: MetricDetailViewModel) async {
        await Task.yield()
        for _ in 0..<50 {
            if !viewModel.isLoading { return }
            await Task.yield()
        }
    }

    private func makeVM(
        hrv: StubHRVService = StubHRVService(),
        sleep: StubSleepService = StubSleepService(),
        steps: StubStepsService = StubStepsService(),
        workout: StubWorkoutService = StubWorkoutService(),
        body: StubBodyService = StubBodyService(),
        heartRate: HeartRateQuerying? = nil,
        history: MetricHistoryQuerying = DetailHistoryDates()
    ) -> MetricDetailViewModel {
        MetricDetailViewModel(
            hrvService: hrv,
            sleepService: sleep,
            stepsService: steps,
            workoutService: workout,
            bodyService: body,
            heartRateService: heartRate,
            historyService: history
        )
    }

    @Test("Visible period paging stops at the frozen latest and earliest starts")
    func visiblePeriodPagingBounds() {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 75, lastUpdated: Date(), metricUnit: "ms")
        let latest = vm.scrollPosition
        #expect(!vm.canStepForward)
        #expect(vm.canStepBackward)
        vm.stepVisiblePeriod(by: 1)
        #expect(vm.scrollPosition == latest)
        vm.stepVisiblePeriod(by: -1)
        #expect(vm.scrollPosition == latest.addingTimeInterval(-vm.selectedPeriod.visibleDomainSeconds))
        #expect(vm.canStepForward)
        vm.stepVisiblePeriod(by: 1)
        #expect(vm.scrollPosition == latest)
        vm.scrollPosition = vm.scrollDomain.lowerBound
        #expect(!vm.canStepBackward)
        vm.stepVisiblePeriod(by: -1)
        #expect(vm.scrollPosition == vm.scrollDomain.lowerBound)
        vm.stepVisiblePeriod(by: 0)
        #expect(vm.scrollPosition == vm.scrollDomain.lowerBound)
    }

    @Test("Metric history keeps the authorization boundary separate from the first sample")
    func limitedHistoryBoundary() async {
        let boundary = Date().addingTimeInterval(-2 * 86_400)
        let vm = makeVM(history: DetailHistoryDates(oldest: nil, limitedStart: boundary))

        vm.configure(category: .weight, currentValue: 70, lastUpdated: nil)
        await vm.loadData()
        #expect(vm.earliestHistoryDate == nil)
        #expect(vm.limitedHistoryStartDate == boundary)

        vm.configure(category: .steps, currentValue: 0, lastUpdated: nil)
        #expect(vm.limitedHistoryStartDate == nil)
    }

    @Test("Weight history does not repeatedly shrink and expand the Y axis")
    func historyYAxisRemainsStable() async {
        let today = calendar.startOfDay(for: Date())
        let first = today.addingTimeInterval(-400 * 86400)
        let second = today.addingTimeInterval(-800 * 86400)
        let vm = makeVM(body: StubBodyService(weightSamples: [
            BodyCompositionSample(value: 75, date: today),
            BodyCompositionSample(value: 65, date: first),
            BodyCompositionSample(value: 74, date: second)
        ]), history: DetailHistoryDates(oldest: second))
        vm.configure(category: .weight, currentValue: 75, lastUpdated: today)
        await vm.loadData()
        let initial = vm.weightYDomain
        vm.scrollPosition = first
        await vm.loadVisibleHistoryIfNeeded()
        let expanded = vm.weightYDomain
        #expect(expanded.lowerBound < initial.lowerBound)
        vm.scrollPosition = second
        await vm.loadVisibleHistoryIfNeeded()
        #expect(vm.weightYDomain == expanded)
    }

    @Test("Continuous scrolling starts prefetch immediately and does not cancel it")
    func continuousScrollKeepsPrefetch() async {
        let service = StubHeartRateService(historySamples: [VitalSample(value: 60, date: Date())])
        let oldest = Date(timeIntervalSince1970: 1_293_840_000)
        let vm = makeVM(heartRate: service, history: DetailHistoryDates(oldest: oldest))
        vm.configure(category: .heartRate, currentValue: 60, lastUpdated: Date())
        await vm.loadData()
        await service.suspendNextFetch()
        vm.scrollPosition = oldest
        // No debounce sleep or explicit load call: the scroll itself starts the query.
        while !(await service.isSuspended()) { await Task.yield() }
        for offset in 1...10 {
            vm.scrollPosition = oldest.addingTimeInterval(Double(offset) * 3600)
            await Task.yield()
        }
        #expect(await service.requestedIntervals.count == 2)
        await service.resumeFetch()
        await vm.loadVisibleHistoryIfNeeded()
        #expect(await service.cancellationAtResume == [false, false])
        #expect(await service.requestedIntervals.count == 2)
        #expect(!vm.isLoading)
    }

    @Test("A period reload cannot be superseded by scroll prefetch")
    func periodReloadWinsOverScroll() async {
        let service = StubHeartRateService(historySamples: [VitalSample(value: 60, date: Date())])
        let vm = makeVM(heartRate: service)
        vm.configure(category: .heartRate, currentValue: 60, lastUpdated: Date())
        await vm.loadData()
        await service.suspendNextFetch()
        vm.selectedPeriod = .year
        while !(await service.isSuspended()) { await Task.yield() }
        await vm.loadVisibleHistoryIfNeeded()
        #expect(await service.requestedIntervals.count == 2)
        await service.resumeFetch()
        while vm.isLoading { await Task.yield() }
        #expect(vm.summaryStats?.count == 1)
    }

    @Test("Scrolling inside a loaded recent window does not refetch")
    func recentScrollReusesWindow() async {
        let service = StubHeartRateService(historySamples: [VitalSample(value: 60, date: Date())])
        let vm = makeVM(heartRate: service)
        vm.configure(category: .heartRate, currentValue: 60, lastUpdated: Date())
        await vm.loadData()
        let initialCount = await service.requestedIntervals.count
        vm.scrollPosition = vm.scrollPosition.addingTimeInterval(-86400)
        await vm.loadVisibleHistoryIfNeeded()
        #expect(await service.requestedIntervals.count == initialCount)
    }

    // MARK: - HRV

    @Test("HRV loads chart data from collection query")
    func hrvLoadsData() async {
        let today = calendar.startOfDay(for: Date())
        let hrv = StubHRVService(hrvCollection: [
            (date: calendar.date(byAdding: .day, value: -2, to: today)!, average: 45.0),
            (date: calendar.date(byAdding: .day, value: -1, to: today)!, average: 50.0),
            (date: today, average: 55.0),
        ])
        let vm = makeVM(hrv: hrv)
        vm.configure(category: .hrv, currentValue: 55, lastUpdated: Date())

        await vm.loadData()

        #expect(vm.chartData.count == 3)
        #expect(vm.summaryStats != nil)
        #expect(vm.summaryStats!.average == 50.0) // (45+50+55)/3
        #expect(vm.isLoading == false)
        #expect(vm.errorMessage == nil)
    }

    // MARK: - RHR

    @Test("RHR loads range data with min/max")
    func rhrLoadsRangeData() async {
        let today = calendar.startOfDay(for: Date())
        let hrv = StubHRVService(rhrCollection: [
            (date: calendar.date(byAdding: .day, value: -1, to: today)!, min: 58, max: 66, average: 62),
            (date: today, min: 55, max: 68, average: 60),
        ])
        let vm = makeVM(hrv: hrv)
        vm.configure(category: .rhr, currentValue: 60, lastUpdated: Date())

        await vm.loadData()

        #expect(vm.rangeData.count == 2)
        #expect(vm.rangeData.first!.min == 58.0)
        #expect(vm.rangeData.first!.max == 66.0)
        #expect(vm.chartData.count == 2)
    }

    // MARK: - Steps

    @Test("Steps loads from collection query")
    func stepsLoadsCollection() async {
        let today = calendar.startOfDay(for: Date())
        let steps = StubStepsService(stepsCollection: [
            (date: calendar.date(byAdding: .day, value: -1, to: today)!, sum: 8000),
            (date: today, sum: 6321),
        ])
        let vm = makeVM(steps: steps)
        vm.configure(category: .steps, currentValue: 10049, lastUpdated: Date())

        await vm.loadData()

        // Chart data includes gap-filled dates (all days in range)
        #expect(vm.chartData.count >= 2)
        // Verify actual data points are present
        let nonZero = vm.chartData.filter { $0.value > 0 }
        #expect(nonZero.count == 2)
        #expect(vm.summaryStats!.sum == 14321.0)
        #expect(vm.currentValue == 6321.0)
    }

    @Test("Shared history captures only the current window and keeps recorded zero")
    func periodShareSnapshotUsesVisibleRecords() async throws {
        let today = calendar.startOfDay(for: Date())
        let earlier = calendar.date(byAdding: .day, value: -8, to: today)!
        let zeroDay = calendar.date(byAdding: .day, value: -2, to: today)!
        let steps = StubStepsService(stepsCollection: [
            (date: earlier, sum: 1_001), (date: zeroDay, sum: 0), (date: today, sum: 2_000)
        ])
        let vm = makeVM(steps: steps)
        vm.configure(category: .steps, currentValue: 2_000, lastUpdated: Date())
        await vm.loadData()
        let current = try #require(vm.periodShareSnapshot(title: "Steps"))
        #expect(current.primaryValue == 2_000.0.formattedWithSeparator())
        #expect(current.series.first?.points.map(\.value) == [0, 2_000])
        vm.scrollPosition = earlier
        let historical = try #require(vm.periodShareSnapshot(title: "Steps"))
        #expect(historical.start == earlier)
        #expect(historical.series.first?.points.contains { $0.date == today } == false)
    }

    // MARK: - Exercise

    @Test("Exercise groups workouts by day")
    func exerciseGroupsByDay() async {
        let today = calendar.startOfDay(for: Date())
        let workouts = StubWorkoutService(workouts: [
            WorkoutSummary(id: "1", type: "Running", duration: 1800, calories: 200, distance: nil, date: today),
            WorkoutSummary(id: "2", type: "Yoga", duration: 3600, calories: 150, distance: nil, date: today),
        ])
        let vm = makeVM(workout: workouts)
        vm.configure(category: .exercise, currentValue: 90, lastUpdated: Date())

        await vm.loadData()

        // Chart data includes gap-filled dates (all days in range)
        #expect(vm.chartData.count >= 1)
        // Both workouts on same day → 1 non-zero chart point = 90 min
        let nonZero = vm.chartData.filter { $0.value > 0 }
        #expect(nonZero.count == 1)
        #expect(nonZero.first!.value == 90.0) // (1800+3600)/60
    }

    // MARK: - Weight

    @Test("Weight chart reaches 2011 while rendering only the visible buffer")
    func weightChartFullHistoryWindow() async throws {
        let oldest = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_293_840_000))
        let samples = (0..<5500).map {
            BodyCompositionSample(value: 70 + Double($0 % 10), date: oldest.addingTimeInterval(Double($0) * 86400))
        }
        let vm = makeVM(body: StubBodyService(weightSamples: samples), history: DetailHistoryDates(oldest: oldest))
        vm.configure(category: .weight, currentValue: 75, lastUpdated: Date())
        await vm.loadData()
        #expect(vm.chartData.count < 40)
        #expect(vm.scrollDomain.lowerBound <= oldest)
        #expect(vm.visibleWeightChartData.count < 40)
        let yDomain = vm.weightYDomain
        vm.scrollPosition = oldest
        #expect(vm.weightYDomain == yDomain)
        await vm.loadVisibleHistoryIfNeeded()
        #expect(vm.visibleWeightChartData.contains { $0.date == oldest })
        #expect(vm.visibleWeightChartData.count < 40)
        #expect(vm.scrollPosition == oldest)
        #expect(!vm.isLoading)
    }

    @Test("Weight loads raw samples for week period")
    func weightLoadsSamples() async {
        let today = Date()
        let body = StubBodyService(weightSamples: [
            BodyCompositionSample(value: 75.0, date: calendar.date(byAdding: .day, value: -3, to: today)!),
            BodyCompositionSample(value: 74.5, date: calendar.date(byAdding: .day, value: -1, to: today)!),
            BodyCompositionSample(value: 74.8, date: today),
        ])
        let vm = makeVM(body: body)
        vm.configure(category: .weight, currentValue: 74.8, lastUpdated: Date())

        await vm.loadData()

        #expect(vm.chartData.count == 3)
        #expect(vm.summaryStats!.min == 74.5)
        #expect(vm.summaryStats!.max == 75.0)
    }

    @Test("Weight day period preserves multiple same-day samples")
    func weightDayPeriodPreservesIntradaySamples() async {
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let firstCandidate = now.addingTimeInterval(-30 * 60)
        let first = Swift.max(firstCandidate, today.addingTimeInterval(60))
        let secondCandidate = now.addingTimeInterval(-5 * 60)
        let second = Swift.max(secondCandidate, first.addingTimeInterval(60))
        let body = StubBodyService(weightSamples: [
            BodyCompositionSample(value: 75.0, date: first),
            BodyCompositionSample(value: 74.0, date: second),
        ])
        let vm = makeVM(body: body)
        vm.configure(category: .weight, currentValue: 74.0, lastUpdated: second)
        vm.selectedPeriod = .day
        await waitForAutomaticReload(of: vm)

        #expect(vm.chartData.count == 2)
        #expect(vm.chartData.map(\.date) == [first, second])
        #expect(vm.summaryStats?.average == 74.5)
    }

    @Test("Heart rate day period requests hourly history buckets")
    func heartRateDayPeriodUsesHourlyBuckets() async {
        let today = calendar.startOfDay(for: Date())
        let hourlySamples = [
            VitalSample(value: 72, date: calendar.date(byAdding: .hour, value: 0, to: today)!),
            VitalSample(value: 76, date: calendar.date(byAdding: .hour, value: 4, to: today)!),
            VitalSample(value: 70, date: calendar.date(byAdding: .hour, value: 8, to: today)!),
        ]
        let heartRate = StubHeartRateService(historySamples: hourlySamples)
        let vm = makeVM(heartRate: heartRate)
        vm.configure(category: .heartRate, currentValue: 70, lastUpdated: hourlySamples.last?.date)
        vm.selectedPeriod = .day
        await waitForAutomaticReload(of: vm)

        let requestedIntervals = await heartRate.requestedIntervals
        #expect(requestedIntervals == [DateComponents(hour: 1)])
        #expect(vm.chartData.count == hourlySamples.count)
        #expect(vm.chartData.map(\.value) == hourlySamples.map(\.value))
    }

    // MARK: - Sleep

    @Test("Sleep week mode loads daily durations with stacked data")
    func sleepWeekMode() async {
        let today = calendar.startOfDay(for: Date())
        let sleep = StubSleepService(dailySleep: [
            (date: calendar.date(byAdding: .day, value: -1, to: today)!, totalMinutes: 420, stageBreakdown: [.deep: 90, .core: 240, .rem: 90]),
            (date: today, totalMinutes: 450, stageBreakdown: [.deep: 100, .core: 250, .rem: 100]),
        ])
        let vm = makeVM(sleep: sleep)
        vm.configure(category: .sleep, currentValue: 450, lastUpdated: Date())

        await vm.loadData()

        // Chart data includes gap-filled dates (all days in range)
        #expect(vm.chartData.count >= 2)
        let nonZero = vm.chartData.filter { $0.value > 0 }
        #expect(nonZero.count == 2)
        #expect(vm.stackedData.count == 2)
        #expect(vm.stackedData.first!.segments.count == 3)
    }

    @Test("Sleep detail computes average bedtime from recent sleep starts")
    func sleepAverageBedtime() async {
        let today = calendar.startOfDay(for: Date())
        var stagesByDay: [String: [SleepStage]] = [:]

        let samples: [(offset: Int, hour: Int, minute: Int)] = [
            (0, 23, 40),
            (1, 0, 10),
            (2, 23, 55),
        ]

        for sample in samples {
            let referenceDate = calendar.date(byAdding: .day, value: -sample.offset, to: today)!
            stagesByDay[StubSleepService.dayKey(for: referenceDate)] = [
                makeSleepStage(
                    referenceDate: referenceDate,
                    startHour: sample.hour,
                    startMinute: sample.minute,
                    durationMinutes: 420
                )
            ]
        }

        let sleep = StubSleepService(stagesByDay: stagesByDay)
        let vm = makeVM(sleep: sleep)
        vm.configure(category: .sleep, currentValue: 0, lastUpdated: Date())

        await vm.loadData()

        #expect(vm.averageBedtime?.hour == 23)
        #expect(vm.averageBedtime?.minute == 55)
    }

    // MARK: - Empty Data

    @Test("Empty data produces no chart data and nil summary")
    func emptyData() async {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 0, lastUpdated: nil)

        await vm.loadData()

        #expect(vm.chartData.isEmpty)
        #expect(vm.summaryStats == nil)
        #expect(vm.highlights.isEmpty)
    }

    @Test("latest metric load ignores an older delayed response")
    func latestMetricLoadWinsOverOlderResponse() async {
        let today = calendar.startOfDay(for: Date())
        let service = SequencedMetricHRVService(
            firstCollection: [
                (date: calendar.date(byAdding: .day, value: -1, to: today)!, average: 42),
                (date: today, average: 48),
            ],
            secondCollection: [
                (date: today, average: 60),
            ]
        )
        let vm = MetricDetailViewModel(hrvService: service)
        vm.configure(category: .hrv, currentValue: 60, lastUpdated: Date())

        let firstTask = Task {
            await vm.loadData()
        }

        await service.waitUntilFirstFetchStarts()
        await vm.loadData()

        #expect(vm.chartData.count == 1)
        #expect(vm.chartData.first?.value == 60)

        await service.resumeFirstFetch()
        await firstTask.value

        #expect(vm.chartData.count == 1)
        #expect(vm.chartData.first?.value == 60)
        #expect(vm.isLoading == false)
    }

    // MARK: - Highlights

    @Test("Highlights include high, low, and trend for sufficient data")
    func highlightsBuilt() async {
        let today = calendar.startOfDay(for: Date())
        var points: [(date: Date, average: Double)] = []
        for i in 0..<8 {
            let date = calendar.date(byAdding: .day, value: -i, to: today)!
            // Create trending data: first half ~40, second half ~60
            let value = i < 4 ? Double(60 + i) : Double(40 + i)
            points.append((date: date, average: value))
        }
        let hrv = StubHRVService(hrvCollection: points)
        let vm = makeVM(hrv: hrv)
        vm.configure(category: .hrv, currentValue: 55, lastUpdated: Date())

        await vm.loadData()

        #expect(vm.highlights.count >= 2) // At least high and low
        let types = Set(vm.highlights.map(\.type))
        #expect(types.contains(.high))
        #expect(types.contains(.low))
    }

    // MARK: - Previous Period Summary

    @Test("Summary includes previousPeriodAverage when prev data exists")
    func previousPeriodAverage() async {
        let today = calendar.startOfDay(for: Date())
        let hrv = StubHRVService(hrvCollection: [
            (date: today, average: 50.0),
        ])
        let vm = makeVM(hrv: hrv)
        vm.configure(category: .hrv, currentValue: 50, lastUpdated: Date())

        await vm.loadData()

        // Previous period data also comes from the same stub (returns hrvCollection for any range)
        // Since stub returns 1 point for both current and previous, previousPeriodAverage should be set
        #expect(vm.summaryStats != nil)
        #expect(vm.summaryStats!.previousPeriodAverage != nil)
    }

    // MARK: - Loading State

    @Test("isLoading is false after load completes")
    func loadingState() async {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 0, lastUpdated: nil)

        #expect(vm.isLoading == false)
        await vm.loadData()
        #expect(vm.isLoading == false)
    }

    // MARK: - Trend Line

    @Test("computeTrendLine returns nil for fewer than 3 points")
    func trendLineTooFewPoints() {
        let data = [
            ChartDataPoint(date: Date(), value: 10),
            ChartDataPoint(date: Date().addingTimeInterval(3600), value: 20),
        ]
        let result = MetricDetailViewModel.computeTrendLine(
            from: data, period: .week, scrollPosition: data[0].date
        )
        #expect(result == nil)
    }

    @Test("computeTrendLine returns 2 points for valid data")
    func trendLineValidData() {
        let start = Date()
        let data = (0..<7).map { i in
            ChartDataPoint(
                date: start.addingTimeInterval(Double(i) * 86400),
                value: 40 + Double(i) * 2
            )
        }
        let result = MetricDetailViewModel.computeTrendLine(
            from: data, period: .week, scrollPosition: start
        )
        #expect(result != nil)
        #expect(result!.count == 2)
        // Linear data → trend should go from ~40 to ~52
        #expect(result!.first!.value < result!.last!.value)
    }

    @Test("computeTrendLine ignores data outside visible window")
    func trendLineWindowFiltering() {
        let start = Date()
        // Data way before the visible window
        let oldData = (0..<5).map { i in
            ChartDataPoint(
                date: start.addingTimeInterval(Double(i - 30) * 86400),
                value: 100
            )
        }
        // Data in the visible window
        let visibleData = (0..<5).map { i in
            ChartDataPoint(
                date: start.addingTimeInterval(Double(i) * 86400),
                value: 50 + Double(i)
            )
        }
        let allData = oldData + visibleData
        let result = MetricDetailViewModel.computeTrendLine(
            from: allData, period: .week, scrollPosition: start
        )
        #expect(result != nil)
        // Trend should reflect visible data (~50-54), not the old data (100)
        #expect(result!.first!.value < 60)
    }

    // MARK: - Visible Range Label

    @Test("visibleRangeLabel returns non-empty string")
    func visibleRangeLabel() {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 50, lastUpdated: Date())

        let label = vm.visibleRangeLabel
        #expect(!label.isEmpty)
    }

    @Test("visibleRangeLabel shows inclusive end date for week window")
    func visibleRangeLabelUsesInclusiveWeekEndDate() {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 50, lastUpdated: Date())

        let scrollDate = calendar.date(from: DateComponents(year: 2026, month: 3, day: 5))!
        let expectedEnd = calendar.date(byAdding: .day, value: 6, to: scrollDate)!
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")

        vm.scrollPosition = scrollDate

        let expected = "\(formatter.string(from: scrollDate)) – \(formatter.string(from: expectedEnd))"
        #expect(vm.visibleRangeLabel == expected)
    }

    @Test("configure resets scrollPosition to current period start")
    func configureResetsScrollPosition() {
        let vm = makeVM()
        vm.scrollPosition = Date()

        vm.configure(category: .hrv, currentValue: 50, lastUpdated: Date())

        #expect(vm.scrollPosition == TimePeriod.week.dateRange.start)
    }

    @Test("scrollDomain extends to next day boundary for current period")
    func scrollDomainUsesAlignedUpperBound() {
        let vm = makeVM()
        vm.configure(category: .hrv, currentValue: 50, lastUpdated: Date())

        let currentRange = TimePeriod.week.dateRange
        let expectedUpperBound = TimePeriod.week.scrollDomainUpperBound(referenceDate: currentRange.end)

        #expect(vm.scrollDomain.upperBound == expectedUpperBound)
        #expect(vm.scrollDomain.upperBound > currentRange.end)
    }

    private func makeSleepStage(
        referenceDate: Date,
        startHour: Int,
        startMinute: Int,
        durationMinutes: Int
    ) -> SleepStage {
        let start = calendar.date(bySettingHour: startHour, minute: startMinute, second: 0, of: referenceDate) ?? referenceDate
        let end = start.addingTimeInterval(Double(durationMinutes * 60))
        return SleepStage(stage: .core, duration: end.timeIntervalSince(start), startDate: start, endDate: end)
    }
}

private struct DetailHistoryDates: MetricHistoryQuerying {
    var oldest: Date? = nil
    var limitedStart: Date? = nil
    func earliestDate(for category: HealthMetric.Category) async throws -> Date? { oldest }
    func limitedReadStartDate(for category: HealthMetric.Category) async -> Date? { limitedStart }
    func latestDate(for category: HealthMetric.Category, before end: Date) async throws -> Date? {
        oldest.flatMap { $0 < end ? $0 : nil }
    }
}
