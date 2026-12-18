import SwiftUI
import Charts

/// Bar chart for Steps and Exercise metrics.
/// Supports period-aware x-axis stride, scrollable horizontal axis, and selection interaction.
struct BarChartView: View {
    let data: [ChartDataPoint]
    let period: TimePeriod
    var tintColor: Color = DS.Color.steps
    var valueLabel: String = "Value"
    var unitSuffix: String = ""
    var trendLine: [ChartDataPoint]?
    var trendAverages: [TrendAverageSegment] = []
    var scrollDomain: ClosedRange<Date>?
    @Binding var scrollPosition: Date

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 220

    @Environment(\.appTheme) private var theme

    @State private var selectedDate: Date?
    @State private var selectionGestureState = ChartSelectionGestureState()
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
                    BarMark(
                        x: .value("Date", point.date, unit: xUnit),
                        y: .value(valueLabel, point.value),
                        width: barWidth
                    )
                    .foregroundStyle(barColor(for: point))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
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
                        .foregroundStyle(tintColor.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .interpolationMethod(.linear)
                    }
                }

                if selectedDate != nil, let point = selectedPoint {
                    RuleMark(x: .value("Selected", point.date, unit: xUnit))
                        .foregroundStyle(theme.accentColor.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
            .chartXScale(domain: resolvedXDomain(scrollDomain: scrollDomain, dates: data.map(\.date)))
            .chartYScale(domain: yDomain)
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
                        value: "\(point.value.formattedWithSeparator())\(unitSuffix)",
                        anchor: anchor,
                        chartSize: chartSize,
                        plotFrame: plotFrame,
                        dateFormat: headerDateFormat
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
        StandardChartAccessibility(title: valueLabel, data: data, unitSuffix: unitSuffix, valueFormat: "%.0f")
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
        case .day:        .automatic
        case .week:       .automatic
        case .month:      .automatic
        case .sixMonths:  .fixed(8)
        case .year:       .fixed(16)
        }
    }

    /// Y-axis domain with top padding to prevent clipping.
    private var yDomain: ClosedRange<Double> {
        guard let maxVal = data.map(\.value).max(), maxVal > 0 else {
            return 0...100
        }
        let padding = maxVal * 0.1
        return 0...(maxVal + padding)
    }

    private var selectedPoint: ChartDataPoint? {
        guard let selectedDate else { return nil }
        return ChartSelectionInteraction.nearestPoint(to: selectedDate, in: data, date: \.date)
    }

    private func barColor(for point: ChartDataPoint) -> Color {
        if selectedDate != nil {
            return point.id == selectedPoint?.id ? tintColor : tintColor.opacity(0.3)
        }
        return tintColor
    }

    private var headerDateFormat: Date.FormatStyle {
        period == .day ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day()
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
