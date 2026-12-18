import SwiftUI
import Charts

/// Range bar chart for RHR (min-max capsule bars with average line).
/// Each bar shows the min-max range for a time unit, with a line marking the average.
struct RangeBarChartView: View {
    let data: [RangeDataPoint]
    let period: TimePeriod
    var tintColor: Color = DS.Color.rhr
    var trendLine: [ChartDataPoint]?
    var trendAverages: [TrendAverageSegment] = []
    var scrollDomain: ClosedRange<Date>?
    @Binding var scrollPosition: Date

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 220

    @Environment(\.appTheme) private var theme

    @State private var selectedDate: Date?
    @State private var selectionGestureState = ChartSelectionGestureState()
    private enum Labels {
        static let average = String(localized: "Avg")
    }

    var body: some View {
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
                    // Capsule bar for min-max range
                    BarMark(
                        x: .value("Date", point.date, unit: xUnit),
                        yStart: .value("Min", point.min),
                        yEnd: .value("Max", point.max),
                        width: barWidth
                    )
                    .foregroundStyle(barColor(for: point))
                    .clipShape(Capsule())
                }

                // Average trend line
                ForEach(data) { point in
                    LineMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value("Avg", point.average)
                    )
                    .foregroundStyle(tintColor.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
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

                // Trend line (linear regression)
                if let trendLine, trendLine.count >= 2 {
                    ForEach(trendLine) { point in
                        LineMark(
                            x: .value("Trend", point.date),
                            y: .value("TrendValue", point.value),
                            series: .value("Series", "trend")
                        )
                        .foregroundStyle(tintColor.opacity(0.4))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .interpolationMethod(.linear)
                    }
                }

                if let point = selectedPoint {
                    RuleMark(x: .value("Selected", point.date, unit: xUnit))
                        .foregroundStyle(theme.accentColor.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartYScale(domain: yDomain)
            .chartXScale(domain: effectiveXDomain)
            .chartXAxis {
                AxisMarks(values: period.visibleAxisDates(around: scrollPosition)) { _ in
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
                        value: "\(Int(point.min).formattedWithSeparator)–\(Int(point.max).formattedWithSeparator) bpm (\(Labels.average) \(Int(point.average).formattedWithSeparator))",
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

    private var chartDescriptor: RangeChartAccessibility {
        RangeChartAccessibility(title: "Resting Heart Rate", data: data, unitSuffix: "bpm")
    }

    // MARK: - Helpers

    private var xUnit: Calendar.Component {
        switch period {
        case .day:        .hour
        case .sixMonths:  .weekOfYear
        case .year:       .month
        default:          .day
        }
    }

    private var barWidth: MarkDimension {
        switch period {
        case .day:        .fixed(6)
        case .week:       .fixed(12)
        case .month:      .fixed(6)
        case .sixMonths:  .fixed(8)
        case .year:       .fixed(16)
        }
    }

    private var effectiveXDomain: ClosedRange<Date> {
        resolvedXDomain(scrollDomain: scrollDomain, dates: data.map(\.date))
    }

    /// Y-axis domain with padding to prevent clipping.
    private var yDomain: ClosedRange<Double> {
        guard let minVal = data.map(\.min).min(),
              let maxVal = data.map(\.max).max() else {
            return 40...100
        }
        let range = maxVal - minVal
        let padding = max(range * 0.15, 2)
        return (minVal - padding)...(maxVal + padding)
    }

    private var selectedPoint: RangeDataPoint? {
        guard let selectedDate else { return nil }
        return ChartSelectionInteraction.nearestPoint(to: selectedDate, in: data, date: \.date)
    }

    private func barColor(for point: RangeDataPoint) -> Color {
        if selectedDate != nil {
            return point.id == selectedPoint?.id ? tintColor : tintColor.opacity(0.3)
        }
        return tintColor
    }

    private func selectedAnchor(
        for point: RangeDataPoint,
        proxy: ChartProxy,
        plotFrame: CGRect
    ) -> CGPoint? {
        ChartSelectionInteraction.anchor(
            xPosition: proxy.position(forX: point.date),
            yPosition: proxy.position(forY: point.average),
            plotFrame: plotFrame
        )
    }

}
