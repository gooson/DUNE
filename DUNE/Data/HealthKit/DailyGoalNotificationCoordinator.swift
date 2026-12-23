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
        let calendar = throttle.calendar
        let title: String
        if hasSteps && hasWater {
            let bothExceeded = stepMetric.map { $0.value > ($0.reference ?? $0.value) } == true
                && water.map { $0.value > $0.goal } == true
            title = AdaptiveNotificationCopy.choose(
                bothExceeded ? String(localized: "✨ Both daily goals exceeded") : String(localized: "✨ Two daily goals complete"),
                alternatives: [String(localized: "Steps and water goals reached")],
                on: now, calendar: calendar
            )
        } else if hasSteps, let stepMetric, let goal = stepMetric.reference {
            title = EvaluateHealthInsightUseCase.stepGoalTitle(total: stepMetric.value, goal: goal, now: now)
        } else {
            let exceeded = water.map { $0.value > $0.goal } == true
            title = AdaptiveNotificationCopy.choose(
                exceeded ? String(localized: "💧 Beyond your water goal") : String(localized: "💧 Today's water goal is complete"),
                alternatives: [String(localized: "Your water goal is checked off")],
                on: now, calendar: calendar
            )
        }

        var details: [String] = []
        var metrics: [CelebrationSnapshot.Metric] = []
        if hasSteps, let stepMetric, let goal = stepMetric.reference {
            let total = Int(stepMetric.value)
            let target = Int(goal)
            details.append(AdaptiveNotificationCopy.choose(
                String(localized: "\(total) of \(target) steps"),
                alternatives: [String(localized: "\(total) steps · goal \(target)")],
                on: now, calendar: calendar
            ))
            metrics.append(stepMetric)
        }
        if hasWater, let water {
            details.append(AdaptiveNotificationCopy.choose(
                String(localized: "\(water.value) mL of \(water.goal) mL"),
                alternatives: [String(localized: "\(water.value) mL water · goal \(water.goal) mL")],
                on: now, calendar: calendar
            ))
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
