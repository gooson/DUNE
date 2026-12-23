import SwiftUI
import Charts

/// 28-day training load bar chart shown on the Activity tab.
/// Each bar represents daily training load, color-coded by intensity zone.
struct TrainingLoadChartView: View {
    let data: [TrainingLoadDataPoint]
    let period: VolumePeriod
    var isTrainingLoadHistoryComplete = true

    @Environment(\.appTheme) private var theme

    @State private var selectedDate: Date?
    @State private var scrollPosition: Date = .now
    @State private var cachedMovingAverage: [ChartDataPoint] = []
    @State private var cachedWeekSummary: String?
    @State private var selectionGestureState = ChartSelectionGestureState()
    @State private var lastSelectionProbeLabel = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Training Load", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))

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
                                .accessibilityIdentifier("training-volume-chart-visible-range")
                        }
                    }
                }
                Spacer()
            }

            if data.isEmpty {
                placeholderView
            } else {
                if let point = displayedPoint {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(point.date, format: .dateTime.month(.abbreviated).day())
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                            Text(point.load.formattedWithSeparator(fractionDigits: 1))
                                .font(.largeTitle.weight(.bold).monospacedDigit())
                                .minimumScaleFactor(0.8)
                                .accessibilityIdentifier("training-load-selected-value")
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("training-load-selected-day")
                }

                GeometryReader { geometry in
                    chartView(availableWidth: geometry.size.width)
                }
                .frame(height: 140)
                .clipped()
                .overlay { chartAccessibilitySurface }

                if let summary = cachedWeekSummary {
                    Text(summary)
                        .accessibilityIdentifier("training-volume-chart-week-summary")
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }

                // Legend
                HStack(spacing: DS.Spacing.md) {
                    legendItem(color: DS.Color.positive, label: "Low")
                    legendItem(color: DS.Color.caution, label: "Moderate")
                    legendItem(color: DS.Color.scoreTired, label: "High")
                    legendItem(color: DS.Color.negative, label: "Very High")
                }
                .font(.caption2)
                PeriodShareFooter(isAvailable: hasSharePoints, tint: DS.Color.activity) { shareSnapshot }
            }
        }
        .padding(DS.Spacing.md)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        .onAppear {
            recalculateChartData()
            resetScrollPosition()
        }
        .onChange(of: data) { previous, updated in
            recalculateChartData()
            if previous.first?.date != updated.first?.date || previous.last?.date != updated.last?.date {
                resetScrollPosition()
            }
        }
    }

    private var shareWindow: Range<Date>? {
        ActivityDailyHistoryShare.visibleWindow(domain: xDomain, start: scrollPosition, period: period,
                                               isScrollable: isScrollable)
    }

    private var hasSharePoints: Bool {
        guard let window = shareWindow else { return false }
        return data.contains { window.contains($0.date) && isShareObservation($0) }
    }

    private func isShareObservation(_ point: TrainingLoadDataPoint) -> Bool {
        point.isObserved && point.load.isFinite && (isTrainingLoadHistoryComplete || point.source != nil)
    }

    private var shareSnapshot: PeriodShareSnapshot? {
        guard let window = shareWindow else { return nil }
        let points = data.filter(isShareObservation).map { ChartDataPoint(date: $0.date, value: $0.load) }
        let previousStart = Calendar.current.date(byAdding: .day, value: -period.days, to: window.lowerBound) ?? window.lowerBound
        let comparisonData = data.filter { $0.date >= previousStart && $0.date < window.upperBound }
        let complete = isTrainingLoadHistoryComplete && comparisonData.allSatisfy(\.isObserved)
        // Retain the plotted rolling average wherever all seven inputs were observed.
        let availableAverageDates = Set(data.indices.dropFirst(6).compactMap { index -> Date? in
            data[(index - 6)...index].allSatisfy(isShareObservation) ? data[index].date : nil
        })
        let average = cachedMovingAverage.filter { availableAverageDates.contains($0.date) }
        let visibleComplete = isTrainingLoadHistoryComplete && data.filter { window.contains($0.date) }.allSatisfy(\.isObserved)
        let notice = visibleComplete ? nil : String(localized: "Some workout data could not be loaded.")
        let title = String(localized: "Training Load")
        return ActivityDailyHistoryShare.makeTrend(title: title, metric: title, basis: String(localized: "Daily totals"),
            window: window, period: period, points: points, movingAverage: average,
            summarizesTotal: true, isComplete: complete, notice: notice, movingAverageGapThreshold: 36 * 3600)
    }

    private func recalculateChartData() {
        cachedMovingAverage = computeMovingAverage()
        cachedWeekSummary = computeWeekSummary()
    }

    // MARK: - Chart

    private func chartView(availableWidth: CGFloat) -> some View {
        Chart {
            ForEach(data) { point in
                BarMark(
                    x: .value("Date", point.date, unit: .day),
                    y: .value("Load", point.load)
                )
                .foregroundStyle(barColor(for: point))
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .accessibilityLabel(Text(point.date, format: .dateTime.year().month(.wide).day()))
                .accessibilityValue(Text(point.load.formattedWithSeparator(fractionDigits: 1)))
            }

            if cachedMovingAverage.count >= 2 {
                ForEach(cachedMovingAverage) { point in
                    LineMark(
                        x: .value("Date", point.date, unit: .day),
                        y: .value("Average", point.value),
                        series: .value("Series", "avg")
                    )
                    .foregroundStyle(DS.Color.activity.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
                }
            }

            if let point = selectedPoint {
                RuleMark(x: .value("Selected", point.date, unit: .day))
                    .foregroundStyle(theme.accentColor.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .chartXAxis {
            // Compact phone and Duo plots cannot fit seven localized month/day labels.
            // Only the tick density changes; every bar remains selectable by date.
            AxisMarks(values: .stride(by: .day, count: availableWidth < 500
                                     ? max(2, period.chartAxisStrideCount)
                                     : period.chartAxisStrideCount)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .foregroundStyle(theme.sandColor)
                AxisGridLine()
                    .foregroundStyle(theme.accentColor.opacity(0.30))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisValueLabel()
                    .foregroundStyle(theme.sandColor)
                AxisGridLine()
                    .foregroundStyle(theme.accentColor.opacity(0.30))
            }
        }
        .chartYScale(domain: 0...(maxLoad * 1.15))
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
                    value: point.load.formattedWithSeparator(fractionDigits: 1),
                    anchor: anchor,
                    chartSize: chartSize,
                    plotFrame: plotFrame,
                    dateFormat: .dateTime.month(.abbreviated).day()
                )
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.selection, trigger: selectedPoint?.date)
        .onChange(of: selectedPoint?.date) { _, newValue in
            guard let newValue else { return }
            lastSelectionProbeLabel = newValue.formatted(date: .abbreviated, time: .omitted)
        }
        .chartSelectionUITestProbe(
            lastSelectionProbeLabel,
            identifier: "training-volume-chart-training-load-selection-probe"
        )
    }

    // MARK: - Helpers

    private var placeholderView: some View {
        VStack(spacing: DS.Spacing.sm) {
            Image(systemName: "chart.bar.fill")
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text("Training load will appear as you exercise")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
    }

    private func barColor(for point: TrainingLoadDataPoint) -> Color {
        switch point.load {
        case ..<2:   DS.Color.positive
        case 2..<4:  DS.Color.caution
        case 4..<7:  DS.Color.scoreTired
        default:     DS.Color.negative
        }
    }

    private func legendItem(color: Color, label: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label).foregroundStyle(DS.Color.textSecondary)
        }
    }

    private var maxLoad: Double {
        let maxVal = data.map(\.load).max() ?? 0
        return Swift.max(maxVal, 1)
    }

    private var xDomain: ClosedRange<Date> {
        resolvedDayBucketXDomain(dates: data.map(\.date))
    }

    private var isScrollable: Bool {
        data.count > period.days
    }

    private var chartAccessibilitySurface: some View {
        ChartUITestSurface(
            identifier: "training-volume-chart-training-load",
            label: "Training Load Chart",
            value: isScrollable ? visibleRangeLabel : ""
        )
    }

    private var visibleRangeLabel: String {
        period.visibleRangeLabel(from: scrollPosition)
    }

    private var displayedPoint: TrainingLoadDataPoint? {
        selectedPoint ?? data.max(by: { $0.date < $1.date })
    }

    private var selectedPoint: TrainingLoadDataPoint? {
        guard let selectedDate else { return nil }
        return ChartSelectionInteraction.nearestPoint(to: selectedDate, in: data, date: \.date)
    }

    private func selectedAnchor(
        for point: TrainingLoadDataPoint,
        proxy: ChartProxy,
        plotFrame: CGRect
    ) -> CGPoint? {
        ChartSelectionInteraction.anchor(
            xPosition: proxy.position(forX: point.date),
            yPosition: proxy.position(forY: point.load),
            plotFrame: plotFrame
        )
    }

    private func resetScrollPosition() {
        guard let latestDate = data.map(\.date).max() else { return }
        let preferredStart = period.initialVisibleStart(latestDate: latestDate)
        scrollPosition = preferredStart < xDomain.lowerBound ? xDomain.lowerBound : preferredStart
    }

    /// 7-day rolling average
    private func computeMovingAverage() -> [ChartDataPoint] {
        guard data.count >= 7 else { return [] }
        var result: [ChartDataPoint] = []
        for i in 6..<data.count {
            let window = data[(i - 6)...i]
            let avg = window.reduce(0) { $0 + $1.load } / Double(window.count)
            guard avg.isFinite, !avg.isNaN else { continue }
            result.append(ChartDataPoint(date: data[i].date, value: avg))
        }
        return result
    }

    /// This week's total vs last week
    private func computeWeekSummary() -> String? {
        guard let totals = TrainingLoadWeekTotals(data: data, today: Date(), calendar: .current) else { return nil }
        let thisWeek = totals.current
        let lastWeek = totals.previous

        guard thisWeek > 0 || lastWeek > 0 else { return nil }

        let formattedTotal = thisWeek.formattedWithSeparator(fractionDigits: 1)
        if lastWeek > 0 {
            let change = ((thisWeek - lastWeek) / lastWeek) * 100
            guard change.isFinite, !change.isNaN else { return String(localized: "Last 7 days \(formattedTotal)") }
            let arrow = change == 0 ? "" : (change > 0 ? "↑" : "↓")
            let formattedChange = abs(change).formattedWithSeparator()
            return String(localized: "Last 7 days \(formattedTotal) (\(arrow)\(formattedChange)%)")
        }
        return String(localized: "Last 7 days \(formattedTotal)")
    }
}

// MARK: - Data Point

struct TrainingLoadDataPoint: Identifiable, Equatable {
    var id: Date { date }
    let date: Date
    let load: Double
    let source: TrainingLoad.LoadSource?
    var isObserved = true
}
