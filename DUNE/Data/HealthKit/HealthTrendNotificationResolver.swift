import Foundation

/// Coalesces observer bursts; a late update always gets a fresh completed-day query.
actor HealthTrendNotificationResolver {
    private let query: any HealthTrendQuerying
    private let settings: HealthTrendSettingsStore
    private let throttle: NotificationThrottleStore
    private let delivery: any NotificationService
    private let recordInbox: @Sendable (HealthInsight) -> Void
    private var pendingMetrics: Set<HealthTrendMetric> = []
    private var pending: Date?
    private var evaluating = false

    init(query: any HealthTrendQuerying = HealthTrendQueryService(), settings: HealthTrendSettingsStore = .shared,
         throttle: NotificationThrottleStore = .shared, delivery: any NotificationService,
         recordInbox: @escaping @Sendable (HealthInsight) -> Void = { _ in }) {
        self.recordInbox = recordInbox
        self.query = query
        self.settings = settings
        self.throttle = throttle
        self.delivery = delivery
    }

    func evaluate(now: Date, metrics: Set<HealthTrendMetric> = Set(HealthTrendMetric.allCases)) async {
        guard settings.isEnabled else { return }
        if evaluating {
            pending = max(now, pending ?? now)
            pendingMetrics.formUnion(metrics)
            return
        }
        evaluating = true
        defer { evaluating = false }
        var next: Date? = now
        var nextMetrics = metrics
        while let date = next {
            await evaluateOnce(now: date, requestedMetrics: nextMetrics)
            next = pending
            nextMetrics = pendingMetrics
            pending = nil
            pendingMetrics = []
        }
    }

    private func evaluateOnce(now: Date, requestedMetrics: Set<HealthTrendMetric>) async {
        let metrics = requestedMetrics.filter { settings.isEnabled(for: $0) }
        let calendar = throttle.calendar
        await withTaskGroup(of: (HealthTrendMetric, [HealthTrendDay]?).self) { group in
            for metric in metrics {
                group.addTask { [query] in
                    do { return (metric, try await query.fetchDays(for: metric, referenceDate: now, calendar: calendar)) }
                    catch {
                        AppLogger.notification.error("[HealthTrend] Query failed: \(error.localizedDescription)")
                        return (metric, nil)
                    }
                }
            }
            for await (metric, days) in group {
                guard let days, settings.isEnabled(for: metric) else { continue }
                let comparison = EvaluateHealthTrendUseCase.evaluate(metric: metric, days: days, referenceDate: now, calendar: calendar)
                let claim = throttle.claimHealthTrend(comparison: comparison, days: days, now: now)
                guard claim != .none, let insight = Self.insight(for: comparison, now: now) else { continue }
                if claim == .inboxOnly { recordInbox(insight) }
                else { await delivery.send(insight) }
            }
        }
    }

    static func insight(for comparison: HealthTrendComparison, now: Date) -> HealthInsight? {
        guard comparison.isReady, comparison.direction != nil,
              let recentAverage = comparison.recentAverage, let baselineAverage = comparison.baselineAverage else { return nil }
        let name: String = switch comparison.metric {
        case .sleep: String(localized: "Sleep")
        case .hrv: String(localized: "HRV")
        case .restingHeartRate: String(localized: "Resting Heart Rate")
        case .steps: String(localized: "Steps")
        case .weight: String(localized: "Weight")
        }
        let direction = comparison.direction == .increase ? String(localized: "Above previous average for 5 days") : String(localized: "Below previous average for 5 days")
        let recent = recentAverage.formatted(.number.precision(.fractionLength(1)))
        let baseline = baselineAverage.formatted(.number.precision(.fractionLength(1)))
        let unit: String = switch comparison.metric {
        case .sleep: String(localized: "min")
        case .hrv: "ms"
        case .restingHeartRate: "bpm"
        case .steps: String(localized: "steps")
        case .weight: "kg"
        }
        let body: String
        if comparison.metric == .sleep {
            let recentDuration = Duration.seconds(recentAverage * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
            let baselineDuration = Duration.seconds(baselineAverage * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
            let difference = recentAverage - baselineAverage
            let delta = (difference < 0 ? "−" : "+") + Duration.seconds(abs(difference) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
            body = String(localized: "Recent average: \(recentDuration). Previous average: \(baselineDuration). Change: \(delta).")
        } else {
            body = String(localized: "Recent average: \(recent) \(unit). Previous average: \(baseline) \(unit).")
        }
        return HealthInsight(type: .healthTrend, title: "\(name) · \(direction)",
                             body: body,
                             severity: .attention, date: now,
                             route: .healthTrend(metric: comparison.metric, referenceDate: comparison.referenceDate))
    }
}
