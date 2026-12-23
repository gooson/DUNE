import Foundation
import Testing
@testable import DUNE

private actor GoalDelivery: NotificationService {
    private var sent: [HealthInsight] = []
    let authorized: Bool
    private var failuresRemaining: Int
    init(authorized: Bool = true, failures: Int = 0) {
        self.authorized = authorized
        self.failuresRemaining = failures
    }
    func requestAuthorization() async throws -> Bool { authorized }
    func isAuthorized() async -> Bool { authorized }
    func send(_ insight: HealthInsight) async { sent.append(insight) }
    func send(_ insight: HealthInsight, replacingIdentifier: String) async { sent.append(insight) }
    func sendDailyGoal(_ insight: HealthInsight) async -> Bool {
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            return false
        }
        sent.append(insight)
        return true
    }
    func messages() -> [HealthInsight] { sent }
}

private struct GoalSteps: StepsQuerying {
    let value: Double?
    func fetchSteps(for date: Date) async throws -> Double? { value }
    func fetchLatestSteps(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
    func fetchStepsCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, sum: Double)] { [] }
}

@Suite("Daily goal notification")
struct DailyGoalNotificationCoordinatorTests {
    private func context(authorized: Bool = true) -> (DailyGoalNotificationCoordinator, GoalDelivery, NotificationThrottleStore, NotificationSettingsStore) {
        let defaults = UserDefaults(suiteName: "goal.notification.\(UUID())")!
        let delivery = GoalDelivery(authorized: authorized)
        let throttle = NotificationThrottleStore(defaults: defaults)
        let settings = NotificationSettingsStore(defaults: defaults)
        return (DailyGoalNotificationCoordinator(delivery: delivery, stepsService: GoalSteps(value: nil), settings: settings, throttle: throttle), delivery, throttle, settings)
    }

    @Test("Concurrent grouped evaluations claim one notification")
    func concurrentGrouped() async {
        let (coordinator, delivery, _, _) = context()
        let now = Date()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 {
                group.addTask { await coordinator.evaluate(now: now, steps: 12_345, water: (2100, 2000)) }
            }
        }
        let messages = await delivery.messages()
        #expect(messages.count == 1)
        #expect(messages.first?.celebration?.kind == .goals)
        #expect(messages.first?.celebration?.metrics.count == 2)
        #expect(messages.first?.route == .notificationHub)
    }

    @Test("Daily grouped copy rotates while actual totals and goals remain present")
    func groupedCopyRotation() async throws {
        let (coordinator, delivery, _, _) = context()
        let now = Date()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        for date in [now, tomorrow] {
            await coordinator.evaluate(now: date, steps: 12_345, water: (2100, 2000))
        }
        let messages = await delivery.messages()
        #expect(messages.count == 2)
        let first = try #require(messages.first)
        let last = try #require(messages.last)
        #expect(first.title != last.title)
        #expect(first.body != last.body)
        for message in messages {
            #expect(message.celebration?.metrics.map(\.value) == [12_345, 2100])
            #expect(message.celebration?.metrics.map(\.reference) == [10_000, 2000])
            #expect(message.route == .notificationHub)
        }
    }

    @Test("A failed delivery releases both goals for the next evaluation")
    func failedDeliveryCanRecover() async {
        let defaults = UserDefaults(suiteName: "goal.failure.\(UUID())")!
        let delivery = GoalDelivery(failures: 1)
        let throttle = NotificationThrottleStore(defaults: defaults)
        let coordinator = DailyGoalNotificationCoordinator(delivery: delivery, stepsService: GoalSteps(value: nil),
                                                          settings: NotificationSettingsStore(defaults: defaults), throttle: throttle)
        let now = Date()
        await coordinator.evaluate(now: now, steps: 12_345, water: (2100, 2000))
        #expect(await delivery.messages().isEmpty)
        #expect(throttle.canSend(for: .stepGoal, now: now))
        #expect(throttle.canSend(for: .waterGoal, now: now))
        await coordinator.evaluate(now: now, steps: 12_345, water: (2100, 2000))
        await coordinator.evaluate(now: now, steps: 12_345, water: (2100, 2000))
        #expect(await delivery.messages().count == 1)
        #expect(!throttle.canSend(for: .stepGoal, now: now))
        #expect(!throttle.canSend(for: .waterGoal, now: now))
    }

    @Test("Late independent goal sends once without waiting")
    func lateWater() async {
        let (coordinator, delivery, _, _) = context()
        let now = Date()
        await coordinator.evaluate(now: now, steps: 10_100, water: nil)
        await coordinator.evaluate(now: now, steps: 10_100, water: (2200, 2000))
        await coordinator.evaluate(now: now, steps: 10_100, water: (2300, 2000))
        let messages = await delivery.messages()
        #expect(messages.count == 2)
        #expect(messages[0].celebration?.kind == .steps)
        #expect(messages[1].celebration?.kind == .water)
        #expect(messages[0].route == nil)
        #expect(messages[1].route == .notificationHub)
    }

    @Test("Invalid and disabled candidates are excluded")
    func invalidAndDisabled() async {
        let (coordinator, delivery, _, settings) = context()
        settings.setEnabled(false, for: .waterGoal)
        await coordinator.evaluate(steps: .infinity, water: (2200, 2000))
        await coordinator.evaluate(steps: -10, water: (2200, 0))
        #expect(await delivery.messages().isEmpty)
    }

    @Test("Permission prevents claiming a goal")
    func permission() async {
        let (coordinator, delivery, throttle, _) = context(authorized: false)
        await coordinator.evaluate(steps: 12_000, water: nil)
        #expect(await delivery.messages().isEmpty)
        #expect(throttle.reserveDailyGoals([.stepGoal], now: Date())?.goals == [.stepGoal])
    }
}
