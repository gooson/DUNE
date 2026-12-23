import Foundation

/// Fixed-duration history pages and raw-point summaries shared by score detail screens.
enum ScoreDetailHistory {
    static func window(
        for period: TimePeriod,
        referenceDate: Date,
        calendar: Calendar = .current
    ) -> (latestStart: Date, domain: ClosedRange<Date>) {
        let end = period == .day
            ? referenceDate
            : period.scrollDomainUpperBound(referenceDate: referenceDate, calendar: calendar)
        let latestStart = end.addingTimeInterval(-period.visibleDomainSeconds)
        let lowerBound = latestStart.addingTimeInterval(
            -Double(period.scrollBufferPeriods) * period.visibleDomainSeconds
        )
        return (latestStart, lowerBound...end)
    }

    static func summary(
        from points: [ChartDataPoint], start: Date, duration: TimeInterval, coverageStart: Date? = nil
    ) -> MetricSummary? {
        guard duration.isFinite, duration > 0 else { return nil }
        let end = start.addingTimeInterval(duration)
        let previousStart = start.addingTimeInterval(-duration)
        let values = points.filter { $0.date >= start && $0.date < end }.map(\.value)
        let hasFullPreviousCoverage = coverageStart.map { previousStart >= $0 } ?? true
        let previous = hasFullPreviousCoverage
            ? points.filter { $0.date >= previousStart && $0.date < start }.map(\.value) : []
        return HealthDataAggregator.computeSummary(
            from: values, previousPeriodValues: previous.isEmpty ? nil : previous
        )
    }
}

extension PeriodShareSnapshot {
    @MainActor
    static func scoreHistory(title: String, preset: WavePreset, rangeLabel: String,
                             start: Date, duration: TimeInterval, period: TimePeriod, points: [ChartDataPoint],
                             trend: [ChartDataPoint]?, summary: MetricSummary?) -> Self? {
        guard let summary, duration.isFinite, duration > 0 else { return nil }
        let end = start.addingTimeInterval(duration)
        let visible = points.filter { $0.date >= start && $0.date < end }
        var series = [Series(label: title, kind: .line, points: visible)]
        if trend != nil, let visibleTrend = MetricDetailViewModel.computeTrendLine(
            from: visible, period: period, scrollPosition: start
        ) {
            series.append(.init(label: String(localized: "Trend"), kind: .line, points: visibleTrend, isOverlay: true))
        }
        let facts = [
            HeroShareSnapshot.Fact(title: String(localized: "Avg"), value: summary.average.formattedWithSeparator()),
            HeroShareSnapshot.Fact(title: String(localized: "Min"), value: summary.min.formattedWithSeparator()),
            HeroShareSnapshot.Fact(title: String(localized: "Max"), value: summary.max.formattedWithSeparator())
        ]
        let comparison = summary.changePercentage.flatMap { $0.isFinite ? averageChangeText($0) : nil }
        return Self(title: title, rangeLabel: rangeLabel, basis: String(localized: "Score"),
                    primaryLabel: String(localized: "Avg"), primaryValue: summary.average.formattedWithSeparator(),
                    unit: "", start: start, end: end, series: series, facts: facts, comparison: comparison,
                    preset: preset)
    }

    static func averageChangeText(_ change: Double) -> String {
        let magnitude = abs(change).formattedWithSeparator(fractionDigits: 1)
        if change > 0 { return String(localized: "Your average is \(magnitude)% higher than last period") }
        if change < 0 { return String(localized: "Your average is \(magnitude)% lower than last period") }
        return String(localized: "Your average is unchanged from last period")
    }

}
