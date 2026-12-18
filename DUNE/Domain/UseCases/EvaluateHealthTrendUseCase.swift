import Foundation

/// A fixed calendar window, independent of the existing consecutive-delta TrendAnalysis.
enum EvaluateHealthTrendUseCase {
    static let historyDays = 31

    static func evaluate(
        metric: HealthTrendMetric,
        days: [HealthTrendDay],
        referenceDate: Date,
        calendar: Calendar = .current
    ) -> HealthTrendComparison {
        let end = calendar.startOfDay(for: referenceDate)
        let recentStart = calendar.date(byAdding: .day, value: -5, to: end) ?? end
        let baselineStart = calendar.date(byAdding: .day, value: -historyDays, to: end) ?? recentStart
        let values = validDailyValues(metric: metric, days: days, calendar: calendar)
        let baseline = values.filter { $0.key >= baselineStart && $0.key < recentStart }.map(\.value)
        let recent = values.filter { $0.key >= recentStart && $0.key < end }.map(\.value)
        let before = average(baseline)
        let after = average(recent)
        var direction: HealthTrendDirection?
        if baseline.count >= 14, recent.count == 5, let before, let after {
            let delta = after - before
            // Tolerance covers floating-point summation at an exact decimal threshold.
            if abs(delta) + 1e-9 >= metric.threshold {
                if recent.allSatisfy({ $0 > before }) { direction = .increase }
                if recent.allSatisfy({ $0 < before }) { direction = .decrease }
            }
        }
        return HealthTrendComparison(
            metric: metric, referenceDate: end,
            baselineInterval: DateInterval(start: baselineStart, end: recentStart),
            recentInterval: DateInterval(start: recentStart, end: end),
            baselineCount: baseline.count, recentCount: recent.count,
            baselineAverage: before, recentAverage: after, direction: direction
        )
    }

    /// Weight charts display the arithmetic mean of valid raw measurements per
    /// calendar day. Reuse that aggregation before comparison in every consumer.
    static func dailyWeightAverages(
        _ samples: [HealthTrendDay], calendar: Calendar = .current
    ) -> [HealthTrendDay] {
        var totals: [Date: (sum: Double, count: Int)] = [:]
        for sample in samples {
            guard sample.date.timeIntervalSinceReferenceDate.isFinite,
                  HealthTrendMetric.weight.isValid(sample.value) else { continue }
            let day = calendar.startOfDay(for: sample.date)
            var aggregate = totals[day, default: (sum: 0, count: 0)]
            aggregate.sum += sample.value
            aggregate.count += 1
            totals[day] = aggregate
        }
        return totals.map { day, aggregate in
            HealthTrendDay(date: day, value: aggregate.sum / Double(aggregate.count))
        }.sorted { $0.date < $1.date }
    }

    /// The caller supplies daily aggregates. Conflicting duplicates are not raw samples
    /// to average: their date is unknown until a consistent refreshed aggregate arrives.
    static func validDailyValues(
        metric: HealthTrendMetric, days: [HealthTrendDay], calendar: Calendar
    ) -> [Date: Double] {
        var result: [Date: Double] = [:]
        var invalid = Set<Date>()
        for sample in days {
            guard sample.date.timeIntervalSinceReferenceDate.isFinite else { continue }
            let day = calendar.startOfDay(for: sample.date)
            guard metric.isValid(sample.value) else {
                invalid.insert(day)
                continue
            }
            if let existing = result[day], existing != sample.value { invalid.insert(day) }
            result[day] = sample.value
        }
        for day in invalid { result.removeValue(forKey: day) }
        return result
    }

    private static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
