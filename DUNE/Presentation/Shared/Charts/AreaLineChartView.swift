import SwiftUI
import Charts

/// Area line chart for Weight trends.
/// Shows a line with gradient fill area underneath, using Catmull-Rom interpolation.
struct AreaLineChartView: View {
    let data: [ChartDataPoint]
    let period: TimePeriod
    var tintColor: Color = DS.Color.body
    var unitSuffix: String = "kg"
    var trendLine: [ChartDataPoint]?
    var trendAverages: [TrendAverageSegment] = []
    var scrollDomain: ClosedRange<Date>?
    var fixedYDomain: ClosedRange<Double>?
    @Binding var scrollPosition: Date

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 220

    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var selectedDate: Date?
    @State private var selectionGestureState = ChartSelectionGestureState()
    // Correction #105/#165 — computed gradient using theme
    private var areaGradient: LinearGradient {
        LinearGradient(
            colors: [tintColor.opacity(0.22), theme.accentColor.opacity(DS.Opacity.subtle), .clear],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        // Correction #105/#165 — capture gradient before ForEach to avoid per-row allocation
        let resolvedAreaGradient = areaGradient
        Chart {
                ForEach(trendAverages.filter(\.isRecent)) { segment in
                    RectangleMark(
                        xStart: .value("Recent start", segment.start),
                        xEnd: .value("Recent end", segment.end),
                        yStart: .value("Range minimum", yDomain.lowerBound),
                        yEnd: .value("Range maximum", yDomain.upperBound)
                    )
                    .foregroundStyle(tintColor.opacity(0.10))
                }

                ForEach(data) { point in
                    AreaMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value("Weight", point.value)
                    )
                    .foregroundStyle(resolvedAreaGradient)
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value("Weight", point.value)
                    )
                    .foregroundStyle(tintColor)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)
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
                        y: .value("Weight", point.value)
                    )
                    .foregroundStyle(tintColor)
                    .symbolSize(48)

                    RuleMark(x: .value("Selected", point.date, unit: xUnit))
                        .foregroundStyle(theme.accentColor.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartXScale(domain: effectiveXDomain)
            .chartYScale(domain: yDomain)
            .chartXAxis {
                AxisMarks(values: visibleAxisDates) { _ in
                    AxisValueLabel(format: period.axisLabelFormat)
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
                visibleDomainLength: period.visibleDomainSeconds,
                scrollPosition: $scrollPosition,
                selectedDate: $selectedDate,
                selectionState: $selectionGestureState
            ) { proxy, plotFrame, chartSize in
                if let point = selectedPoint,
                   let anchor = selectedAnchor(for: point, proxy: proxy, plotFrame: plotFrame) {
                    FloatingChartSelectionOverlay(
                        date: point.date,
                        value: "\(point.value.formattedWithSeparator(fractionDigits: 1)) \(unitSuffix)",
                        anchor: anchor,
                        chartSize: chartSize,
                        plotFrame: plotFrame
                    )
                    .transition(.opacity)
                }
            }
            .sensoryFeedback(.selection, trigger: selectedPoint?.date)
            .frame(height: chartHeight)
            .clipped()
            .chartDrawAnimation()
            .accessibilityChartDescriptor(chartDescriptor)
    }

    private var chartDescriptor: StandardChartAccessibility {
        StandardChartAccessibility(title: "Weight", data: data, unitSuffix: unitSuffix)
    }

    // MARK: - Helpers

    private var xUnit: Calendar.Component {
        switch period {
        case .day:       .hour
        case .sixMonths: .weekOfYear
        case .year:      .month
        default:         .day
        }
    }


    private var visibleAxisDates: [Date] {
        let calendar = Calendar.current
        let dates = period.visibleAxisDates(around: scrollPosition, calendar: calendar)
        guard dynamicTypeSize.isAccessibilitySize, period == .week else { return dates }

        // Anchor sparse labels to the calendar so ticks stay stable while scrolling.
        // The full date range and all chart data remain available at larger text sizes.
        let firstWeekday = calendar.firstWeekday
        let middleWeekday = (firstWeekday - 1 + 3) % 7 + 1
        return dates.filter {
            let weekday = calendar.component(.weekday, from: $0)
            return weekday == firstWeekday || weekday == middleWeekday
        }
    }

    private var effectiveXDomain: ClosedRange<Date> {
        resolvedXDomain(scrollDomain: scrollDomain, dates: data.map(\.date))
    }

    /// Y-axis domain with padding around min/max values.
    private var yDomain: ClosedRange<Double> {
        if let fixedYDomain { return fixedYDomain }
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
