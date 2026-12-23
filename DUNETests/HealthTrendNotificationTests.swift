import Foundation
import HealthKit
import Testing
import UserNotifications
@testable import DUNE

@Suite("Health trend notification integration")
struct HealthTrendNotificationTests {
    @Test("Granted, provisional and ephemeral notification permissions allow delivery")
    func notificationAuthorization() {
        #expect(NotificationServiceImpl.isDeliveryAuthorized(.authorized))
        #expect(NotificationServiceImpl.isDeliveryAuthorized(.provisional))
        #expect(NotificationServiceImpl.isDeliveryAuthorized(.ephemeral))
        #expect(!NotificationServiceImpl.isDeliveryAuthorized(.denied))
        #expect(!NotificationServiceImpl.isDeliveryAuthorized(.notDetermined))
    }
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9))! }
    private func defaults() -> UserDefaults { UserDefaults(suiteName: "HealthTrendTests.\(UUID())")! }
    private func days(metric: HealthTrendMetric = .hrv) -> [HealthTrendDay] {
        let baseline: Double = metric == .sleep ? 420 : 60
        return (-31 ... -1).map {
            HealthTrendDay(date: calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now))!,
                           value: baseline + ($0 >= -5 ? metric.threshold * 2 : 0))
        }
    }
    private func comparison(_ metric: HealthTrendMetric = .hrv) -> HealthTrendComparison {
        EvaluateHealthTrendUseCase.evaluate(metric: metric, days: days(metric: metric), referenceDate: now, calendar: calendar)
    }
    private func manager(_ defaults: UserDefaults) -> NotificationInboxManager {
        NotificationInboxManager(store: NotificationInboxStore(defaults: defaults), badgeUpdater: { _ in })
    }

    @Test("Opt-in defaults isolate master and per-metric choices")
    func optIn() {
        let store = HealthTrendSettingsStore(defaults: defaults())
        #expect(!store.isEnabled)
        #expect(!store.showsValuesOnLockScreen)
        #expect(!store.isEnabled(for: .sleep))
        #expect(store.isMetricEnabled(.sleep))
        store.isEnabled = true
        store.setEnabled(false, for: .sleep)
        #expect(!store.isEnabled(for: .sleep))
        #expect(store.isEnabled(for: .hrv))
        store.isEnabled = false
        store.isEnabled = true
        #expect(!store.isMetricEnabled(.sleep))
    }

    @Test("Persistent metric-specific episode claim survives restart")
    func persistence() {
        let defaults = defaults()
        let store = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        #expect(store.claimHealthTrend(comparison: comparison(), days: days(), now: now) == .deliver)
        #expect(store.claimHealthTrend(comparison: comparison(.sleep), days: days(metric: .sleep), now: now) == .deliver)
        let restored = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        #expect(restored.claimHealthTrend(comparison: comparison(), days: days(), now: now) == .none)
    }

    @Test("An in-flight step goal coalesces a same-day trend push")
    func reservedStepGoalCoalescesTrend() throws {
        let defaults = UserDefaults(suiteName: "trend.reserved-goal.\(UUID())")!
        let store = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        let reservation = try #require(store.reserveDailyGoals([.stepGoal], now: now))
        #expect(store.claimHealthTrend(comparison: comparison(.steps), days: days(metric: .steps), now: now) == .inboxOnly)
        store.finishDailyGoals(reservation, delivered: true)
    }

    @Test("Legacy sleep message coalesces push but preserves new trend inbox once")
    func legacyCoalescing() async {
        let defaults = defaults()
        let inbox = manager(defaults)
        let settings = HealthTrendSettingsStore(defaults: defaults)
        settings.isEnabled = true
        for metric in HealthTrendMetric.allCases { settings.setEnabled(metric == .sleep, for: metric) }
        let throttle = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        throttle.recordSent(insight: HealthInsight(type: .sleepComplete, title: "Sleep", body: "Recorded", severity: .informational), now: now)
        let delivery = TrendDeliveryRecorder()
        let resolver = HealthTrendNotificationResolver(query: TrendQueryStub(days: days(metric: .sleep)), settings: settings,
            throttle: throttle, delivery: delivery, recordInbox: { inbox.recordSentInsight($0) })
        await resolver.evaluate(now: now)
        await resolver.evaluate(now: now)
        #expect(inbox.items().count == 1)
        #expect(inbox.items().first?.insightType == .healthTrend)
        #expect(await delivery.count == 0)
    }

    @Test("Late completed-day data is reevaluated without a daily evaluation tombstone")
    func lateArrival() async {
        let defaults = defaults()
        let settings = HealthTrendSettingsStore(defaults: defaults)
        settings.isEnabled = true
        for metric in HealthTrendMetric.allCases { settings.setEnabled(metric == .hrv, for: metric) }
        let query = TrendChangingQuery(days: Array(days().dropLast()))
        let delivery = TrendDeliveryRecorder()
        let resolver = HealthTrendNotificationResolver(query: query, settings: settings,
            throttle: NotificationThrottleStore(defaults: defaults, calendar: calendar), delivery: delivery)
        await resolver.evaluate(now: now)
        #expect(await delivery.count == 0)
        await query.update(days())
        await resolver.evaluate(now: now)
        await resolver.evaluate(now: now)
        #expect(await delivery.count == 1)
    }

    @Test("Denied OS permission still saves trend history; disabling later preserves it")
    func deniedPermission() async throws {
        let defaults = defaults()
        let inbox = manager(defaults)
        let settings = HealthTrendSettingsStore(defaults: defaults)
        settings.isEnabled = true
        let service = NotificationServiceImpl(inboxManager: inbox, trendSettings: settings, authorizationCheck: { false })
        let insight = try #require(HealthTrendNotificationResolver.insight(for: comparison(), now: now))
        await service.send(insight)
        settings.isEnabled = false
        #expect(inbox.items().count == 1)
        #expect(inbox.items().first?.body == insight.body)
        await service.send(HealthInsight(type: .rhrAnomaly, title: "Legacy", body: "Legacy", severity: .attention))
        #expect(inbox.items().count == 1)
    }

    @Test("Lock screen privacy hides metric values while inbox retains them")
    func privacy() async throws {
        let defaults = defaults()
        let inbox = manager(defaults)
        let settings = HealthTrendSettingsStore(defaults: defaults)
        let pushes = TrendPushRecorder()
        let service = NotificationServiceImpl(inboxManager: inbox, trendSettings: settings, authorizationCheck: { true },
                                             submit: { await pushes.record(title: $0.content.title, body: $0.content.body) })
        let insight = try #require(HealthTrendNotificationResolver.insight(for: comparison(), now: now))
        await service.send(insight)
        #expect(await pushes.lastBody != insight.body)
        #expect(inbox.items().first?.body == insight.body)
        settings.showsValuesOnLockScreen = true
        await service.send(insight)
        #expect(await pushes.lastBody == insight.body)
    }

    @Test("Observer fetches one metric; foreground checks all even with legacy HRV disabled")
    func observerScope() async {
        let defaults = defaults()
        let settings = HealthTrendSettingsStore(defaults: defaults)
        settings.isEnabled = true
        let legacy = NotificationSettingsStore(defaults: defaults)
        legacy.setAllEnabled(false)
        let query = TrendRequestedMetricsQuery()
        let evaluator = BackgroundNotificationEvaluator(store: HKHealthStore(), notificationService: TrendDeliveryRecorder(),
            settingsStore: legacy, throttleStore: NotificationThrottleStore(defaults: defaults, calendar: calendar),
            trendQuery: query, trendSettings: settings)
        await evaluator.evaluateAndNotify(sampleType: HKQuantityType(.stepCount), now: now)
        #expect(await query.metrics == [.steps])
        await query.clear()
        await evaluator.recheckHealthNotifications(now: now)
        #expect(await Set(query.metrics) == Set(HealthTrendMetric.allCases))
    }

    @Test("Concurrent claims produce exactly one delivery")
    func concurrentClaim() async {
        let store = NotificationThrottleStore(defaults: defaults(), calendar: calendar)
        let comparison = comparison()
        let days = days()
        let now = now
        let count = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<12 {
                group.addTask { store.claimHealthTrend(comparison: comparison, days: days, now: now) == .deliver }
            }
            var count = 0
            for await delivered in group where delivered { count += 1 }
            return count
        }
        #expect(count == 1)
    }

    @Test("A weight trend clears an already buffered weight update before debounce release")
    func bufferedWeightCoalescing() {
        let defaults = defaults()
        let store = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        store.bufferBodyCompositionValue(type: .weightUpdate, formattedValue: "Weight: 61 kg", now: now)
        #expect(store.claimHealthTrend(comparison: comparison(.weight), days: days(metric: .weight), now: now) == .deliver)
        #expect(store.claimAndBuildMergedBody(now: now.addingTimeInterval(2)) == nil)
        // The suppressed value is removed, not just temporarily hidden.
        let key = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationThrottle.bodyCompositionBuffer"
        let stored = defaults.data(forKey: key).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        #expect(stored?.isEmpty == true)
    }

    @Test("A buffered weight suppressed by a trend preserves body-fat and BMI updates")
    func bufferedWeightPreservesSiblings() {
        let store = NotificationThrottleStore(defaults: defaults(), calendar: calendar)
        store.bufferBodyCompositionValue(type: .weightUpdate, formattedValue: "Weight: 61 kg", now: now)
        store.bufferBodyCompositionValue(type: .bodyFatUpdate, formattedValue: "Body Fat: 20%", now: now)
        store.bufferBodyCompositionValue(type: .bmiUpdate, formattedValue: "BMI: 22", now: now)
        #expect(store.claimHealthTrend(comparison: comparison(.weight), days: days(metric: .weight), now: now) == .deliver)
        let body = store.claimAndBuildMergedBody(now: now.addingTimeInterval(2))
        #expect(body?.contains("Weight:") == false)
        #expect(body?.contains("Body Fat: 20%") == true)
        #expect(body?.contains("BMI: 22") == true)
    }

    @Test("A remaining body-fat update keeps its destination after buffered weight suppression")
    func bufferedSiblingKeepsType() {
        let store = NotificationThrottleStore(defaults: defaults(), calendar: calendar)
        store.bufferBodyCompositionValue(type: .weightUpdate, formattedValue: "Weight: 61 kg", now: now)
        store.bufferBodyCompositionValue(type: .bodyFatUpdate, formattedValue: "Body Fat: 20%", now: now)
        #expect(store.claimHealthTrend(comparison: comparison(.weight), days: days(metric: .weight), now: now) == .deliver)
        let merged = store.claimMergedBodyComposition(now: now.addingTimeInterval(2))
        #expect(merged?.body == "Body Fat: 20%")
        #expect(merged?.insightType == .bodyFatUpdate)
    }

    @Test("Insufficient data does not persist an unchanged empty episode")
    func noEmptyEpisodeWrite() {
        let defaults = defaults()
        let store = NotificationThrottleStore(defaults: defaults, calendar: calendar)
        let comparison = EvaluateHealthTrendUseCase.evaluate(metric: .hrv, days: [], referenceDate: now, calendar: calendar)
        #expect(store.claimHealthTrend(comparison: comparison, days: [], now: now) == .none)
        let key = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationThrottle.trend.state.hrv"
        #expect(defaults.object(forKey: key) == nil)
    }

    @Test("Sleep notification uses durations and includes the signed average difference")
    func sleepDurationCopy() throws {
        let insight = try #require(HealthTrendNotificationResolver.insight(for: comparison(.sleep), now: now))
        #expect(
            insight.title == String(localized: "Sleep duration has increased")
            || insight.title.contains(String(localized: "Above previous average for 5 days"))
        )
        #expect(insight.body.contains("+"))
        #expect(!insight.body.contains("480.0"))
        #expect(!insight.body.contains("420.0"))
    }

    @Test("Each trend rotates both title and body while retaining the metric route", arguments: HealthTrendMetric.allCases)
    func trendCopyRotation(metric: HealthTrendMetric) throws {
        let comparison = comparison(metric)
        let next = calendar.date(byAdding: .day, value: 1, to: now)!
        let first = try #require(HealthTrendNotificationResolver.insight(for: comparison, now: now, calendar: calendar))
        let second = try #require(HealthTrendNotificationResolver.insight(for: comparison, now: next, calendar: calendar))
        #expect(first.title != second.title)
        #expect(first.body != second.body)
        #expect(first.route == second.route)
        #expect(first.route == .healthTrend(metric: metric, referenceDate: comparison.referenceDate))
    }

    @Test("Route Codable and notification payload retain metric and evaluation date")
    func routeRoundTrip() throws {
        let route = NotificationRoute.healthTrend(metric: .weight, referenceDate: now)
        #expect(try JSONDecoder().decode(NotificationRoute.self, from: JSONEncoder().encode(route)) == route)
        let inbox = manager(defaults())
        let item = inbox.recordSentInsight(HealthInsight(type: .healthTrend, title: "Trend", body: "Change", severity: .attention, route: route))
        let payload = inbox.notificationUserInfo(for: item)
        inbox.deleteAll()
        inbox.handleNotificationResponse(userInfo: payload)
        #expect(inbox.consumePendingNavigationRequest()?.route == route)
    }
}

private struct TrendQueryStub: HealthTrendQuerying {
    let days: [HealthTrendDay]
    func fetchDays(for metric: HealthTrendMetric, referenceDate: Date, calendar: Calendar) async throws -> [HealthTrendDay] { days }
}
private actor TrendChangingQuery: HealthTrendQuerying {
    var days: [HealthTrendDay]
    init(days: [HealthTrendDay]) { self.days = days }
    func update(_ days: [HealthTrendDay]) { self.days = days }
    func fetchDays(for metric: HealthTrendMetric, referenceDate: Date, calendar: Calendar) async throws -> [HealthTrendDay] { days }
}
private actor TrendDeliveryRecorder: NotificationService {
    var count = 0
    func requestAuthorization() async throws -> Bool { false }
    func isAuthorized() async -> Bool { false }
    func send(_ insight: HealthInsight) async { count += 1 }
    func sendDailyGoal(_ insight: HealthInsight) async -> Bool { false }
    func send(_ insight: HealthInsight, replacingIdentifier: String) async { count += 1 }
}
private actor TrendPushRecorder {
    var lastBody: String?
    func record(title: String, body: String) { lastBody = body }
}

private actor TrendRequestedMetricsQuery: HealthTrendQuerying {
    var metrics: [HealthTrendMetric] = []
    func clear() { metrics = [] }
    func fetchDays(for metric: HealthTrendMetric, referenceDate: Date, calendar: Calendar) async throws -> [HealthTrendDay] {
        metrics.append(metric)
        return []
    }
}
