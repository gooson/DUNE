import Foundation
#if os(iOS)

/// Evaluates confirmed daily totals. Callers supply HealthKit's full-day step total,
/// never the observer delta or an optimistic Watch intake projection.
final class DailyGoalNotificationCoordinator: Sendable {
    static let shared = DailyGoalNotificationCoordinator(
        delivery: NotificationServiceImpl(), stepsService: StepsQueryService(manager: .shared)
    )

    private let delivery: NotificationService
    private let stepsService: StepsQuerying
    private let settings: NotificationSettingsStore
    private let throttle: NotificationThrottleStore

    init(delivery: NotificationService, stepsService: StepsQuerying,
         settings: NotificationSettingsStore = .shared,
         throttle: NotificationThrottleStore = .shared) {
        self.delivery = delivery
        self.stepsService = stepsService
        self.settings = settings
        self.throttle = throttle
    }

    func evaluateWithWater(now: Date = Date(), steps: Double?) async {
        guard Calendar.current.isDateInToday(now) else { return }
        let water = await MainActor.run { IntakePhoneStore.shared.confirmedWaterGoal(on: now) }
        await evaluate(now: now, steps: steps, water: water)
    }

    func evaluateAfterIntakeCommit(now: Date = Date()) async {
        let steps = try? await stepsService.fetchSteps(for: now)
        await evaluateWithWater(now: now, steps: steps)
    }

    func evaluate(now: Date = Date(), steps: Double?, water: (value: Int, goal: Int)?) async {
        guard await delivery.isAuthorized() else { return }
        var candidates: Set<HealthInsight.InsightType> = []
        let stepMetric = steps.flatMap { EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: $0, now: now)?.celebration?.metrics.first }
        if stepMetric != nil, settings.isEnabled(for: .stepGoal) {
            candidates.insert(.stepGoal)
        }
        if let water, (1...100_000).contains(water.value),
           IntakeRecord.amountRange.contains(water.goal), water.value >= water.goal,
           settings.isEnabled(for: .waterGoal) {
            candidates.insert(.waterGoal)
        }
        guard let reservation = throttle.reserveDailyGoals(candidates, now: now) else { return }
        let claimed = reservation.goals

        let hasSteps = claimed.contains(.stepGoal)
        let hasWater = claimed.contains(.waterGoal)
        let title: String
        if hasSteps && hasWater { title = String(localized: "Daily Goals Reached") }
        else if hasSteps { title = String(localized: "Step Goal Reached") }
        else { title = String(localized: "Water Goal Reached") }

        var details: [String] = []
        var metrics: [CelebrationSnapshot.Metric] = []
        if hasSteps, let stepMetric, let goal = stepMetric.reference {
            details.append(String(localized: "\(Int(stepMetric.value)) of \(Int(goal)) steps"))
            metrics.append(stepMetric)
        }
        if hasWater, let water {
            details.append(String(localized: "\(water.value) mL of \(water.goal) mL"))
            metrics.append(.init(label: String(localized: "Hydration"), value: Double(water.value),
                                 unit: .milliliters, reference: Double(water.goal), referenceKind: .goal))
        }
        let body = details.joined(separator: " · ")
        let kind: CelebrationSnapshot.Kind = hasSteps && hasWater ? .goals : (hasSteps ? .steps : .water)
        let snapshot = CelebrationSnapshot(id: "daily-goals-\(now.timeIntervalSince1970)",
                                           occurredAt: now, kind: kind, title: title,
                                           subtitle: body, metrics: metrics)
        let insight = HealthInsight(type: hasSteps ? .stepGoal : .waterGoal, title: title,
                                    body: body, severity: .celebration, date: now,
                                    route: hasSteps && !hasWater ? nil : .notificationHub,
                                    celebration: snapshot)
        let delivered = await delivery.sendDailyGoal(insight)
        throttle.finishDailyGoals(reservation, delivered: delivered)
    }
}
#endif
