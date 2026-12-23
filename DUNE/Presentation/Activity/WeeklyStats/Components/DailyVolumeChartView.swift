import SwiftUI
import Charts

/// Daily volume bar chart showing duration/calories per day within the selected period.
struct DailyVolumeChartView: View {
    let dailyBreakdown: [DailyVolumePoint]
    let period: VolumePeriod
    var isWorkoutHistoryComplete = true

    enum Metric: CaseIterable, Identifiable {
        case duration
        case sessions
        case volume

        var id: Self { self }

        var displayName: String {
            Self.displayNames[self] ?? ""
        }

        private static let displayNames: [Metric: String] = [
            .duration: String(localized: "Duration"),
            .sessions: String(localized: "Sessions"),
            .volume: String(localized: "Volume (kg)"),
        ]
    }

    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var chartHeight: CGFloat = 160

    @State private var selectedMetric: Metric = .duration
    @State private var selectedDate: Date?
    @State private var scrollPosition: Date = .now
    @State private var selectionGestureState = ChartSelectionGestureState()
    @State private var lastSelectionProbeLabel = "none"

    private enum Gradients {
        static let bar = LinearGradient(
            colors: [DS.Color.activity, DS.Color.activity.opacity(0.6)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    chartHeading
                    metricPicker
                        .pickerStyle(.menu)
                        .labelsHidden()
                }
            } else {
                HStack(alignment: .top) {
                    chartHeading
                    Spacer()
                    metricPicker
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 180)
                }
            }

            if dailyBreakdown.isEmpty {
                Text("No workout data for this period.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                chartView
                    .frame(height: chartHeight)
                    .clipped()
                    .overlay { chartAccessibilitySurface }
                    .id(selectedMetric)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: selectedMetric)
                PeriodShareFooter(snapshot: shareSnapshot, tint: DS.Color.activity)
            }
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .onAppear(perform: resetScrollPosition)
        .onChange(of: dailyBreakdown.count) { _, _ in resetScrollPosition() }
    }

    private var shareSnapshot: PeriodShareSnapshot? {
        let unit: String
        switch selectedMetric {
        case .duration: unit = String(localized: "min")
        case .sessions: unit = ""
        case .volume: unit = String(localized: "kg")
        }
        return ActivityDailyHistoryShare.make(
            title: String(localized: "Daily Breakdown"), metric: selectedMetric.displayName,
            unit: unit, period: period, start: isScrollable ? scrollPosition : xDomain.lowerBound,
            dailyBreakdown: dailyBreakdown, isComplete: isWorkoutHistoryComplete, value: valueFor
        )
    }

    // MARK: - Chart

    private var chartHeading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Daily Breakdown")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("weeklystats-chart-heading")
            if isScrollable {
                VStack(alignment: .leading, spacing: 0) {
                    Text(visibleRangeLabel)
                        .font(.caption2)
                        .foregroundStyle(DS.Color.textSecondary)
                        .contentTransition(.numericText())
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(visibleRangeLabel)
                        .accessibilityIdentifier("weeklystats-chart-visible-range")
                }
            }
        }
    }

    private var metricPicker: some View {
        Picker("Metric", selection: $selectedMetric) {
            ForEach(Metric.allCases) { metric in
                Text(metric.displayName).tag(metric)
            }
        }
        .accessibilityIdentifier("weeklystats-chart-metric-picker")
    }

    private var chartView: some View {
        Chart(dailyBreakdown) { point in
            BarMark(
                x: .value("Date", point.date, unit: .day),
                y: .value(selectedMetric.displayName, valueFor(point))
            )
            .foregroundStyle(Gradients.bar)
            .cornerRadius(4)

            if point.id == selectedPoint?.id {
                RuleMark(x: .value("Date", point.date, unit: .day))
                    .foregroundStyle(theme.accentColor.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartXAxis {
            if dynamicTypeSize.isAccessibilitySize {
                AxisMarks(values: accessibleAxisDates) { value in
                    AxisGridLine()
                        .foregroundStyle(theme.accentColor.opacity(0.30))
                    AxisValueLabel(format: axisFormat, centered: false,
                                   anchor: value.index == 0 ? .topLeading : .topTrailing,
                                   collisionResolution: .greedy)
                        .font(.caption2)
                        .foregroundStyle(theme.sandColor)
                }
            } else {
                AxisMarks(values: .stride(by: .day, count: period.chartAxisStrideCount)) { _ in
                    AxisGridLine()
                        .foregroundStyle(theme.accentColor.opacity(0.30))
                    AxisValueLabel(format: axisFormat)
                        .font(.caption2)
                        .foregroundStyle(theme.sandColor)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisValueLabel()
                    .font(.caption2)
                    .foregroundStyle(theme.sandColor)
                AxisGridLine()
                    .foregroundStyle(theme.accentColor.opacity(0.30))
            }
        }
        .chartYScale(domain: 0...(maxY * 1.15))
        .chartXScale(domain: xDomain)
        .scrollableChartSelectionOverlay(
            isScrollable: isScrollable,
            visibleDomainLength: isScrollable ? period.visibleDomainSeconds : nil,
            scrollPosition: isScrollable ? $scrollPosition : nil,
            selectedDate: $selectedDate,
            selectionState: $selectionGestureState
        ) { proxy, plotFrame, chartSize in
            if let point = selectedPoint,
               let anchor = selectedAnchor(for: point, proxy: proxy, plotFrame: plotFrame) {
                FloatingChartSelectionOverlay(
                    date: point.date,
                    value: formattedValue(point),
                    anchor: anchor,
                    chartSize: chartSize,
                    plotFrame: plotFrame
                )
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.selection, trigger: selectedPoint?.date)
        .onChange(of: selectedPoint?.date) { _, newValue in
            guard let newValue else { return }
            lastSelectionProbeLabel = newValue.formatted(date: .abbreviated, time: .omitted)
        }
        .chartSelectionUITestProbe(lastSelectionProbeLabel)
    }

    // MARK: - Helpers

    private var selectedPoint: DailyVolumePoint? {
        guard let selectedDate else { return nil }
        return ChartSelectionInteraction.nearestPoint(to: selectedDate, in: dailyBreakdown, date: \.date)
    }

    private var xDomain: ClosedRange<Date> {
        resolvedDayBucketXDomain(dates: dailyBreakdown.map(\.date))
    }

    private var isScrollable: Bool {
        dailyBreakdown.count > period.days
    }

    // AxisValue indices describe the entire data domain, not the scrolled viewport.
    // Keep two labels inside the visible window and anchor them toward its center.
    private var accessibleAxisDates: [Date] {
        let calendar = Calendar.current
        let start = isScrollable ? max(scrollPosition, xDomain.lowerBound) : xDomain.lowerBound
        let end = min(start.addingTimeInterval(period.visibleDomainSeconds), xDomain.upperBound)
        let first = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start)) ?? start
        let last = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: end)) ?? end
        guard first < last else { return [start] }
        return [first, last]
    }

    private var chartAccessibilitySurface: some View {
        ChartUITestSurface(
            identifier: "weeklystats-chart-daily-volume",
            label: "Daily Breakdown Chart",
            value: isScrollable ? visibleRangeLabel : ""
        )
    }

    private var visibleRangeLabel: String {
        period.visibleRangeLabel(from: scrollPosition)
    }

    private var axisFormat: Date.FormatStyle {
        period == .week
            ? .dateTime.weekday(.abbreviated)
            : .dateTime.month(.abbreviated).day()
    }

    private func selectedAnchor(
        for point: DailyVolumePoint,
        proxy: ChartProxy,
        plotFrame: CGRect
    ) -> CGPoint? {
        ChartSelectionInteraction.anchor(
            xPosition: proxy.position(forX: point.date),
            yPosition: proxy.position(forY: valueFor(point)),
            plotFrame: plotFrame
        )
    }

    private func valueFor(_ point: DailyVolumePoint) -> Double {
        switch selectedMetric {
        case .duration: point.totalDuration / 60.0
        case .sessions: Double(point.segments.count)
        case .volume: point.totalVolume
        }
    }

    private var maxY: Double {
        let values = dailyBreakdown.map { valueFor($0) }
        return Swift.max(values.max() ?? 1, 1)
    }

    private func formattedValue(_ point: DailyVolumePoint) -> String {
        switch selectedMetric {
        case .duration:
            let mins = Int(point.totalDuration / 60.0)
            return "\(mins.formattedWithSeparator) min"
        case .sessions:
            return "\(point.segments.count) sessions"
        case .volume:
            return "\(point.totalVolume.formattedWithSeparator()) kg"
        }
    }

    private func resetScrollPosition() {
        guard let latestDate = dailyBreakdown.map(\.date).max() else { return }
        let preferredStart = period.initialVisibleStart(latestDate: latestDate)
        scrollPosition = preferredStart < xDomain.lowerBound ? xDomain.lowerBound : preferredStart
    }

}

/// Summary for the currently visible day buckets, independent of the initial load period.
enum ActivityDailyHistoryShare {
    static func make(title: String, metric: String, unit: String, period: VolumePeriod, start: Date,
                     dailyBreakdown: [DailyVolumePoint], isComplete: Bool,
                     value: (DailyVolumePoint) -> Double,
                     makeSeries: (([DailyVolumePoint]) -> [PeriodShareSnapshot.Series])? = nil,
                     extraFacts: ([DailyVolumePoint]) -> [HeroShareSnapshot.Fact] = { _ in [] }) -> PeriodShareSnapshot? {
        let calendar = Calendar.current
        let domain = resolvedDayBucketXDomain(dates: dailyBreakdown.map(\.date), calendar: calendar)
        guard let window = visibleWindow(domain: domain, start: start, period: period,
                                         isScrollable: dailyBreakdown.count > period.days),
              let previousStart = calendar.date(byAdding: .day, value: -period.days, to: window.lowerBound) else { return nil }
        let first = window.lowerBound
        let end = window.upperBound
        let visible = dailyBreakdown.filter { $0.date >= first && $0.date < end }
        let known = visible.filter { isComplete || !$0.segments.isEmpty }
        let points = known.map { ChartDataPoint(date: $0.date, value: value($0)) }.filter { $0.value.isFinite }
        guard !points.isEmpty else { return nil }
        let total = points.reduce(0) { $0 + $1.value }
        let previous = dailyBreakdown.filter { $0.date >= previousStart && $0.date < first }
        let previousTotal = previous.reduce(0) { $0 + value($1) }
        let change: String? = isComplete && previous.count == points.count && previous.count == period.days
            ? changeLabel(current: total, previous: previousTotal) : nil
        let summaryFacts = [
            HeroShareSnapshot.Fact(title: String(localized: "Average"), value: (total / Double(points.count)).formattedWithSeparator(fractionDigits: 1)),
            HeroShareSnapshot.Fact(title: String(localized: "Min"), value: (points.map(\.value).min() ?? 0).formattedWithSeparator(fractionDigits: 1)),
            HeroShareSnapshot.Fact(title: String(localized: "Max"), value: (points.map(\.value).max() ?? 0).formattedWithSeparator(fractionDigits: 1))
        ]
        let breakdownFacts = extraFacts(known)
        let facts = breakdownFacts.isEmpty ? summaryFacts : Array((Array(summaryFacts.prefix(1)) + breakdownFacts).prefix(3))
        return PeriodShareSnapshot(
            title: title, rangeLabel: rangeLabel(window), basis: metric,
            primaryLabel: String(localized: "Total"), primaryValue: total.formattedWithSeparator(fractionDigits: 1),
            unit: unit, start: first, end: end,
            series: makeSeries?(known) ?? [.init(label: metric, kind: .bar, points: points)], facts: facts,
            comparison: change, notice: isComplete ? nil : String(localized: "Some workout data could not be loaded."), preset: .train
        )
    }

    static func visibleWindow(domain: ClosedRange<Date>, start: Date, period: VolumePeriod,
                              isScrollable: Bool) -> Range<Date>? {
        let calendar = Calendar.current
        let first = isScrollable ? max(calendar.startOfDay(for: start), domain.lowerBound) : domain.lowerBound
        let end: Date
        if isScrollable {
            guard let next = calendar.date(byAdding: .day, value: period.days, to: first) else { return nil }
            end = min(next, domain.upperBound)
        } else {
            end = domain.upperBound
        }
        guard first < end else { return nil }
        return first..<end
    }

    static func rangeLabel(_ window: Range<Date>) -> String {
        window.lowerBound.formatted(date: .abbreviated, time: .omitted) + " – " +
            window.upperBound.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted)
    }

    static func makeTrend(title: String, metric: String, basis: String, window: Range<Date>,
                          period: VolumePeriod, points: [ChartDataPoint], movingAverage: [ChartDataPoint],
                          summarizesTotal: Bool, isComplete: Bool = true, notice: String? = nil,
                          movingAverageGapThreshold: TimeInterval? = nil) -> PeriodShareSnapshot? {
        let visible = points.filter { window.contains($0.date) && $0.value.isFinite }
        guard !visible.isEmpty else { return nil }
        let values = visible.map(\.value)
        let total = values.reduce(0, +)
        let current = summarizesTotal ? total : total / Double(values.count)
        guard current.isFinite else { return nil }
        let primary = summarizesTotal ? String(localized: "Total") : String(localized: "Average")
        let calendar = Calendar.current
        let spanDays = max(1, calendar.dateComponents([.day], from: window.lowerBound, to: window.upperBound).day ?? period.days)
        let previousStart = calendar.date(byAdding: .day, value: -spanDays, to: window.lowerBound) ?? window.lowerBound
        let previous = points.filter { $0.date >= previousStart && $0.date < window.lowerBound && $0.value.isFinite }
        let previousTotal = previous.reduce(0) { $0 + $1.value }
        let comparison: String?
        if isComplete, !previous.isEmpty, !summarizesTotal || (visible.count == spanDays && previous.count == spanDays) {
            comparison = changeLabel(current: current, previous: summarizesTotal ? previousTotal : previousTotal / Double(previous.count))
        } else {
            comparison = nil
        }
        var series = [PeriodShareSnapshot.Series(label: metric, kind: .bar, points: visible)]
        if movingAverage.count >= 2 {
            series.append(.init(label: String(localized: "Trend"), kind: .line, points: movingAverage,
                                isOverlay: true, gapThreshold: movingAverageGapThreshold))
        }
        let facts = [
            HeroShareSnapshot.Fact(title: String(localized: "Average"), value: (total / Double(values.count)).formattedWithSeparator(fractionDigits: 1)),
            HeroShareSnapshot.Fact(title: String(localized: "Min"), value: (values.min() ?? 0).formattedWithSeparator(fractionDigits: 1)),
            HeroShareSnapshot.Fact(title: String(localized: "Max"), value: (values.max() ?? 0).formattedWithSeparator(fractionDigits: 1))
        ]
        return PeriodShareSnapshot(title: title, rangeLabel: rangeLabel(window), basis: basis,
            primaryLabel: primary, primaryValue: current.formattedWithSeparator(fractionDigits: 1),
            unit: "", start: window.lowerBound, end: window.upperBound, series: series, facts: facts,
            comparison: comparison, notice: notice, preset: .train)
    }

    static func changeLabel(current: Double, previous: Double) -> String? {
        guard previous > 0, current.isFinite, previous.isFinite else { return nil }
        let change = (current - previous) / previous * 100
        guard change.isFinite else { return nil }
        return String(localized: "Previous period") + " · " + change.formattedWithSeparator(fractionDigits: 1, alwaysShowSign: true) + "%"
    }
}
