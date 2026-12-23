import Foundation
import HealthKit
import Testing
@testable import DUNE

private struct StepGoalResolverStepsStub: StepsQuerying {
    let todayTotal: Double?

    func fetchSteps(for date: Date) async throws -> Double? { todayTotal }
    func fetchLatestSteps(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchStepsCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, sum: Double)] { [] }
}

@Suite("BackgroundNotificationEvaluator")
struct BackgroundNotificationEvaluatorTests {

    @Test("Step goal uses authoritative today total instead of incremental sample sum")
    func stepGoalUsesTodayTotal() async {
        let resolver = StepGoalResolver(
            stepsService: StepGoalResolverStepsStub(todayTotal: 10_000)
        )
        let now = Date()
        let sample = HKQuantitySample(
            type: HKQuantityType(.stepCount),
            quantity: HKQuantity(unit: .count(), doubleValue: 500),
            start: now,
            end: now
        )

        let result = await resolver.evaluate(from: [sample], now: now)

        #expect(result?.type == .stepGoal)
    }

    @Test("Step goal ignores empty step payloads even when today total is cached elsewhere")
    func stepGoalIgnoresEmptyPayload() async {
        let resolver = StepGoalResolver(
            stepsService: StepGoalResolverStepsStub(todayTotal: 20_000)
        )
        let now = Date()
        let sample = HKQuantitySample(
            type: HKQuantityType(.stepCount),
            quantity: HKQuantity(unit: .count(), doubleValue: 0),
            start: now,
            end: now
        )

        let result = await resolver.evaluate(from: [sample], now: now)

        #expect(result == nil)
    }
}

private actor NotificationSleepServiceStub: SleepQuerying {
    let totalMinutes: Double?
    let shouldThrow: Bool
    private(set) var queriedDates: [Date] = []

    init(totalMinutes: Double?, shouldThrow: Bool = false) {
        self.totalMinutes = totalMinutes
        self.shouldThrow = shouldThrow
    }

    func fetchLastNightSleepSummary(for date: Date) async throws -> SleepSummary? {
        queriedDates.append(date)
        if shouldThrow { throw CocoaError(.fileReadUnknown) }
        guard let totalMinutes else { return nil }
        return SleepSummary(totalSleepMinutes: totalMinutes, deepSleepRatio: 0.2, remSleepRatio: 0.2, date: date)
    }
    func fetchSleepStages(for date: Date) async throws -> [SleepStage] { [] }
    func fetchLatestSleepStages(withinDays days: Int) async throws -> (stages: [SleepStage], date: Date)? { nil }
    func fetchDailySleepDurations(start: Date, end: Date) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] { [] }
}

private actor SleepNotificationDeliverySpy: NotificationService {
    private(set) var insights: [HealthInsight] = []
    func requestAuthorization() async throws -> Bool { true }
    func isAuthorized() async -> Bool { true }
    func send(_ insight: HealthInsight) async { insights.append(insight) }
    func sendDailyGoal(_ insight: HealthInsight) async -> Bool {
        insights.append(insight)
        return true
    }
    func send(_ insight: HealthInsight, replacingIdentifier: String) async { insights.append(insight) }
}

private actor NightlyHRVQueryStub: NightlyHRVQuerying {
    var nights: [EvaluateNightlyHRVAlertUseCase.Night] = []
    private(set) var queries = 0

    func setNights(_ nights: [EvaluateNightlyHRVAlertUseCase.Night]) { self.nights = nights }

    func fetchNights(through now: Date, calendar: Calendar) async throws -> [EvaluateNightlyHRVAlertUseCase.Night] {
        queries += 1
        return nights
    }
}

@Suite("Nightly HRV observer delivery")
struct NightlyHRVObserverTests {
    private struct RefreshStub: AppRefreshCoordinating {
        func requestRefresh(source: RefreshSource) async -> Bool { false }
        func forceRefresh() async {}
        func invalidateCacheOnly() async {}
        func makeRefreshStream() async -> AsyncStream<RefreshSource> { AsyncStream { $0.finish() } }
    }

    @Test("Either sync order delivers once after an empty or partial first batch", arguments: [true, false], [true, false])
    func observerSyncOrder(sleepFirst: Bool, firstBatchHasNormalMedian: Bool) async throws {
        let name = "hrv-observer-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_735_722_000)
        let today = calendar.startOfDay(for: now)
        let settings = NotificationSettingsStore(defaults: defaults)
        settings.setEnabled(false, for: .sleepDebt)
        let query = NightlyHRVQueryStub()
        let delivery = SleepNotificationDeliverySpy()
        let evaluator = BackgroundNotificationEvaluator(
            store: HKHealthStore(), notificationService: delivery, settingsStore: settings,
            throttleStore: NotificationThrottleStore(defaults: defaults, calendar: calendar), nightlyHRVQuery: query
        )
        let sleep = HKCategoryType(.sleepAnalysis)
        let hrv = HKQuantityType(.heartRateVariabilitySDNN)
        let stream = EvaluateNightlyHRVAlertUseCase.Stream(source: "watch", device: "first")
        let nights = (-30...0).map { offset in
            EvaluateNightlyHRVAlertUseCase.Night(day: calendar.date(byAdding: .day, value: offset, to: today)!,
                                                 stream: stream, value: offset >= -1 ? 38 : 50)
        }
        if firstBatchHasNormalMedian {
            await query.setNights(Array(nights.dropLast()) + [.init(day: today, stream: stream, value: 50)])
        }
        await evaluator.evaluateAndNotify(sampleType: sleepFirst ? sleep : hrv, now: now)
        #expect(await delivery.insights.isEmpty)

        await query.setNights(nights)
        await evaluator.evaluateAndNotify(sampleType: sleepFirst ? hrv : sleep, now: now)
        async let sleepUpdate: Void = evaluator.evaluateAndNotify(sampleType: sleep, now: now)
        async let hrvUpdate: Void = evaluator.evaluateAndNotify(sampleType: hrv, now: now)
        _ = await (sleepUpdate, hrvUpdate)
        let sent = await delivery.insights
        #expect(sent.count == 1)
        #expect(sent.first?.type == .hrvAnomaly)
        #expect(sent.first?.body.contains("38 ms") == true)
        #expect(await query.queries == 2)

        settings.setEnabled(false, for: .hrvAnomaly)
        await evaluator.evaluateAndNotify(sampleType: hrv, now: now.addingTimeInterval(86_400))
        #expect(await query.queries == 2)
    }

    @Test("Foreground catches a now-settled night without another HealthKit callback")
    @MainActor
    func foregroundRechecksSettledNight() async throws {
        let name = "hrv-foreground-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = Date(timeIntervalSince1970: 1_735_722_000)
        let settings = NotificationSettingsStore(defaults: defaults)
        let query = NightlyHRVQueryStub()
        let delivery = SleepNotificationDeliverySpy()
        let store = HKHealthStore()
        let evaluator = BackgroundNotificationEvaluator(
            store: store, notificationService: delivery, settingsStore: settings,
            throttleStore: NotificationThrottleStore(defaults: defaults, calendar: calendar), nightlyHRVQuery: query
        )
        let observer = HealthKitObserverManager(store: store, coordinator: RefreshStub(), notificationEvaluator: evaluator)
        await evaluator.evaluateAndNotify(sampleType: HKQuantityType(.heartRateVariabilitySDNN), now: now)
        #expect(await delivery.insights.isEmpty)

        let today = calendar.startOfDay(for: now)
        let stream = EvaluateNightlyHRVAlertUseCase.Stream(source: "watch", device: "first")
        await query.setNights((-30...0).map { offset in
            .init(day: calendar.date(byAdding: .day, value: offset, to: today)!, stream: stream, value: offset >= -1 ? 38 : 50)
        })
        let settled = now.addingTimeInterval(DetectNapsUseCase.sleepSessionGap + 1)
        await observer.recheckNightlyHRV(now: settled)
        await observer.recheckNightlyHRV(now: settled)
        #expect(await delivery.insights.count == 1)
    }
}

@Suite("Sleep notification full-night query")
struct SleepNotificationResolverTests {
    @Test("Full-night total replaces an earlier partial batch in sleep debt analysis")
    func replacesPartialNight() async {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let service = NotificationSleepServiceStub(totalMinutes: 480)
        var cached = (1...7).map {
            CalculateSleepDeficitUseCase.Input.DayDuration(
                date: calendar.date(byAdding: .day, value: -$0, to: today)!, totalMinutes: 480
            )
        }
        cached.append(.init(date: today, totalMinutes: 20))
        let result = await SleepNotificationResolver(sleepService: service).evaluate(now: now, cachedDurations: cached)

        #expect(await service.queriedDates == [now])
        #expect(result?.type == .sleepComplete)
        #expect(result?.body == EvaluateHealthInsightUseCase.evaluateSleepComplete(totalMinutes: 480, now: now)?.body)
    }

    @Test("Missing or invalid full-night totals produce no notification", arguments: [nil, 0, -20, Double.nan, Double.infinity] as [Double?])
    func invalidSummaryIsIgnored(minutes: Double?) async {
        let service = NotificationSleepServiceStub(totalMinutes: minutes)
        let result = await SleepNotificationResolver(sleepService: service).evaluate()
        #expect(result == nil)
    }

    @Test("Failed full-night query does not fall back to incomplete data")
    func failedQueryIsIgnored() async {
        let service = NotificationSleepServiceStub(totalMinutes: 20, shouldThrow: true)
        let result = await SleepNotificationResolver(sleepService: service).evaluate()
        #expect(result == nil)
    }

    @Test("Sleep observer queries the full night without requiring an anchored sample")
    func observerBypassesAnchorDelta() async throws {
        let suite = "sleep-notification-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = NotificationSettingsStore(defaults: defaults)
        settings.setEnabled(false, for: .hrvAnomaly)
        let service = NotificationSleepServiceStub(totalMinutes: 480)
        let delivery = SleepNotificationDeliverySpy()
        let evaluator = BackgroundNotificationEvaluator(
            store: HKHealthStore(),
            notificationService: delivery,
            settingsStore: settings,
            throttleStore: NotificationThrottleStore(defaults: defaults),
            sleepService: service
        )

        await evaluator.evaluateAndNotify(sampleType: HKCategoryType(.sleepAnalysis))

        #expect(await service.queriedDates.count == 1)
        #expect(await delivery.insights.count == 1)
    }
}
