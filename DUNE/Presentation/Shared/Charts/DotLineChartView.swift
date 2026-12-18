import SwiftUI
import Charts

struct DotLineChartView: View {
    let data: [ChartDataPoint]
    let baseline: Double?
    let yAxisLabel: String
    var timePeriod: TimePeriod?
    var tintColor: Color = DS.Color.hrv
    var trendLine: [ChartDataPoint]?
    var trendAverages: [TrendAverageSegment] = []
    var scrollDomain: ClosedRange<Date>?
    var scrollPosition: Binding<Date>?
    var visibleDuration: TimeInterval?

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 220
    @ScaledMetric(relativeTo: .caption) private var axisEdgePadding: CGFloat = 8

    @Environment(\.appTheme) private var theme

    @State private var selectedDate: Date?
    @State private var internalScrollPosition: Date = .now
    @State private var selectionGestureState = ChartSelectionGestureState()
    @State private var lastSelectionProbeLabel = "none"
    @State private var cachedYDomain: ClosedRange<Double> = 0...100
    @State private var cachedSpanDays: Int = 0

    var body: some View {
        Chart {
                ForEach(trendAverages.filter(\.isRecent)) { segment in
                    RectangleMark(
                        xStart: .value("Recent start", segment.start),
                        xEnd: .value("Recent end", segment.end),
                        yStart: .value("Range minimum", cachedYDomain.lowerBound),
                        yEnd: .value("Range maximum", cachedYDomain.upperBound)
                    )
                    .foregroundStyle(tintColor.opacity(0.10))
                }

                ForEach(data) { point in
                    LineMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value("Value", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(tintColor.opacity(0.6))

                    // Hide points when data is dense (>30 points)
                    if data.count <= 30 {
                        PointMark(
                            x: .value("Date", point.date, unit: xUnit),
                            y: .value("Value", point.value)
                        )
                        .foregroundStyle(tintColor)
                        .symbolSize(24)
                    }
                }

                // Baseline
                if let baseline {
                    RuleMark(y: .value("Baseline", baseline))
                        .foregroundStyle(.gray.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 3]))
                }

                ForEach(trendAverages) { segment in
                    LineMark(x: .value("Average date", segment.start), y: .value("Average", segment.value), series: .value("Average series", segment.id))
                        .foregroundStyle(segment.isRecent ? tintColor : theme.sandColor)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                    LineMark(x: .value("Average date", segment.end), y: .value("Average", segment.value), series: .value("Average series", segment.id))
                        .foregroundStyle(segment.isRecent ? tintColor : theme.sandColor)
                        .lineStyle(StrokeStyle(lineWidth: 3))
                }

                // Trend line
                if let trendLine, trendLine.count >= 2 {
                    ForEach(trendLine) { point in
                        LineMark(
                            x: .value("Trend", point.date),
                            y: .value("TrendValue", point.value),
                            series: .value("Series", "trend")
                        )
                        .foregroundStyle(tintColor.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .interpolationMethod(.linear)
                    }
                }

                // Selection indicator
                if let point = selectedPoint {
                    PointMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(tintColor)
                    .symbolSize(48)

                    RuleMark(x: .value("Selected", point.date, unit: xUnit))
                        .foregroundStyle(theme.accentColor.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .modifier(DotLineScrollModifier(
                timePeriod: timePeriod, visibleDuration: visibleDuration,
                scrollPosition: scrollPosition ?? $internalScrollPosition
            ))
            .chartYScale(domain: cachedYDomain, range: .plotDimension(padding: axisEdgePadding))
            .chartXScale(domain: effectiveXDomain)
            .chartPlotStyle { plot in
                plot.clipped()
            }
            .chartXAxis {
                AxisMarks(values: visibleAxisDates) { _ in
                    AxisValueLabel(format: axisFormat)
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
            .scrollableChartSelectionOverlay(
                isScrollable: timePeriod != nil,
                visibleDomainLength: visibleDuration ?? timePeriod?.visibleDomainSeconds,
                scrollPosition: scrollPosition ?? $internalScrollPosition,
                selectedDate: $selectedDate,
                selectionState: $selectionGestureState
            ) { proxy, plotFrame, chartSize in
                if let selected = selectedPoint,
                   let anchor = selectedAnchor(for: selected, proxy: proxy, plotFrame: plotFrame) {
                    FloatingChartSelectionOverlay(
                        date: selected.date,
                        value: selected.value.formattedWithSeparator(fractionDigits: 1),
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
            .accessibilityChartDescriptor(chartDescriptor)
            .chartSelectionUITestProbe(lastSelectionProbeLabel)
            .chartSelectionUITestProbe(
                "trend-endpoints:" + (trendLine.map { $0.map { String($0.date.timeIntervalSince1970) }.joined(separator: ",") } ?? "none"),
                identifier: "chart-trend-probe"
            )
            .frame(height: chartHeight)
            .chartDrawAnimation()
            .onAppear {
                cachedYDomain = Self.computeYDomain(from: data)
                cachedSpanDays = Self.computeSpanDays(from: data)
            }
            .onChange(of: data) { _, _ in
                cachedYDomain = Self.computeYDomain(from: data)
                cachedSpanDays = Self.computeSpanDays(from: data)
            }
    }

    private var chartDescriptor: StandardChartAccessibility {
        StandardChartAccessibility(title: yAxisLabel, data: data, unitSuffix: yAxisLabel)
    }

    // MARK: - Helpers

    private var xUnit: Calendar.Component {
        if let timePeriod {
            switch timePeriod {
            case .day:       return .hour
            case .sixMonths: return .weekOfYear
            case .year:      return .month
            default:         return .day
            }
        }
        if cachedSpanDays > 180 { return .month }
        return .day
    }

    private var xStrideComponent: Calendar.Component {
        if let timePeriod {
            return timePeriod.strideComponent
        }
        if cachedSpanDays > 180 { return .month }
        return .day
    }

    private var xStrideCount: Int {
        if let timePeriod {
            return timePeriod.strideCount
        }
        let span = cachedSpanDays
        if span <= 14 { return 2 }
        if span <= 60 { return 7 }
        if span <= 180 { return 14 }
        return 1 // .month component → every month
    }

    private var axisFormat: Date.FormatStyle {
        if let timePeriod {
            return timePeriod.axisLabelFormat
        }
        let span = cachedSpanDays
        if span <= 14 { return .dateTime.day().month(.abbreviated) }
        if span <= 180 { return .dateTime.month(.narrow).day() }
        return .dateTime.month(.abbreviated)
    }

    private static func computeSpanDays(from data: [ChartDataPoint]) -> Int {
        let dates = data.map(\.date)
        guard let first = dates.min(), let last = dates.max() else { return 0 }
        return max(0, Calendar.current.dateComponents([.day], from: first, to: last).day ?? 0)
    }

    private var visibleAxisDates: [Date] {
        if let timePeriod {
            return timePeriod.visibleAxisDates(around: scrollPosition?.wrappedValue ?? internalScrollPosition)
        }
        // Non-scrollable sparklines also use a bounded set of explicit ticks.
        let dates = data.map(\.date).sorted()
        let step = max(1, dates.count / 8)
        return stride(from: 0, to: dates.count, by: step).prefix(10).map { dates[$0] }
    }

    private var effectiveXDomain: ClosedRange<Date> {
        resolvedXDomain(scrollDomain: scrollDomain, dates: data.map(\.date))
    }

    /// Recompute Y-axis domain from data.
    private static func computeYDomain(from data: [ChartDataPoint]) -> ClosedRange<Double> {
        guard let minVal = data.map(\.value).min(),
              let maxVal = data.map(\.value).max() else {
            return 0...100
        }
        let padding = max((maxVal - minVal) * 0.15, 2)
        return (minVal - padding)...(maxVal + padding)
    }

    private var selectedPoint: ChartDataPoint? {
        guard let selectedDate else { return nil }
        return ChartSelectionInteraction.nearestPoint(to: selectedDate, in: data, date: \.date)
    }

    private func selectedAnchor(
        for point: ChartDataPoint,
        proxy: ChartProxy,
        plotFrame: CGRect
    ) -> CGPoint? {
        ChartSelectionInteraction.anchor(
            xPosition: proxy.position(forX: point.date),
            yPosition: proxy.position(forY: point.value),
            plotFrame: plotFrame
        )
    }

}

/// Applies chartXVisibleDomain + chartScrollPosition only when timePeriod is set.
private struct DotLineScrollModifier: ViewModifier {
    let timePeriod: TimePeriod?
    let visibleDuration: TimeInterval?
    @Binding var scrollPosition: Date

    func body(content: Content) -> some View {
        if let timePeriod {
            content
                .chartXVisibleDomain(length: visibleDuration ?? timePeriod.visibleDomainSeconds)
                .chartScrollPosition(x: $scrollPosition)
        } else {
            content
        }
    }
}
