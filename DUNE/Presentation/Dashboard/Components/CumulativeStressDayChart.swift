import Charts
import SwiftUI

/// The score marks and workout lane use one x scale, including unrecorded hours.
struct CumulativeStressDayChart: View {
    let day: CumulativeStressDay
    let hours: ArraySlice<CumulativeStressDay.Hour>
    let selected: CumulativeStressDay.Hour
    let interval: DateInterval
    let select: (CumulativeStressDay.Hour) -> Void

    @Environment(\.appTheme) private var theme
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 190

    var body: some View {
        let domain = scoreDomain
        let laneSize = (domain.upperBound - domain.lowerBound) * 0.18
        let laneBase = domain.lowerBound - laneSize
        let visibleWorkouts = day.workouts(overlapping: interval)

        Chart {
            bar(interval, from: laneBase, to: laneBase + laneSize * 0.65)
                .foregroundStyle(.primary.opacity(0.06))
            bar(selected.interval, from: laneBase, to: domain.upperBound)
                .foregroundStyle(theme.accentColor.opacity(0.14))
            ForEach(hours) { hour in
                if let score = hour.score {
                    PointMark(x: .value("Hour", hour.midpoint), y: .value("Score", score))
                        .foregroundStyle(theme.accentColor)
                        .symbolSize(hour.id == selected.id ? 80 : 30)
                }
            }
            ForEach(Array(zip(hours, hours.dropFirst())), id: \.0.id) { first, second in
                if let firstScore = first.score, let secondScore = second.score {
                    LineMark(x: .value("Hour", first.midpoint), y: .value("Score", firstScore),
                             series: .value("Interval", first.index))
                        .foregroundStyle(theme.accentColor)
                    LineMark(x: .value("Hour", second.midpoint), y: .value("Score", secondScore),
                             series: .value("Interval", first.index))
                        .foregroundStyle(theme.accentColor)
                }
            }
            ForEach(visibleWorkouts) { workout in
                if let visible = CumulativeStressDay.overlap(interval, workout.interval) {
                    bar(visible, from: laneBase, to: laneBase + laneSize * 0.65)
                        .foregroundStyle(DS.Color.activity.opacity(0.32))
                    if let overlap = CumulativeStressDay.overlap(visible, selected.interval) {
                        bar(overlap, from: laneBase, to: laneBase + laneSize * 0.65)
                            .foregroundStyle(DS.Color.activity)
                    }
                }
            }
        }
        .chartXScale(domain: interval.start...interval.end, range: .plotDimension(padding: 0))
        .chartYScale(domain: laneBase...domain.upperBound, range: .plotDimension(padding: 0))
        .chartXAxis {
            AxisMarks(values: xTicks) {
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: yTicks(domain)) {
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let frame = geometry[anchor]
                    plotOverlay(proxy: proxy, frame: frame, domain: domain)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
        }
        .frame(height: height)
    }

    private var xTicks: [Date] {
        if hours.count < 4 { return [interval.start, interval.end] }
        return [interval.start, hours[hours.startIndex + hours.count / 2].id, interval.end]
    }

    private var scoreDomain: ClosedRange<Double> {
        let values = day.hours.compactMap(\.score)
        guard let low = values.min(), let high = values.max() else { return 0...100 }
        let lower = max(0, (floor(low / 5) - 1) * 5)
        let upper = min(100, max(lower + 20, (ceil(high / 5) + 1) * 5))
        return min(lower, upper - 20)...upper
    }

    private func yTicks(_ domain: ClosedRange<Double>) -> [Double] {
        let span = domain.upperBound - domain.lowerBound
        let step = span > 50 ? 20.0 : span > 25 ? 10.0 : 5.0
        return Array(stride(from: domain.lowerBound, through: domain.upperBound, by: step))
    }

    private func bar(_ interval: DateInterval, from low: Double, to high: Double) -> RectangleMark {
        RectangleMark(
            xStart: .value("Start", interval.start), xEnd: .value("End", interval.end),
            yStart: .value("Low", low), yEnd: .value("High", high)
        )
    }

    private func plotOverlay(proxy: ChartProxy, frame: CGRect, domain: ClosedRange<Double>) -> some View {
        ZStack(alignment: .topLeading) {
            if day.scores.value != nil, let top = proxy.position(forY: domain.upperBound),
               let bottom = proxy.position(forY: domain.lowerBound) {
                ForEach(hours.filter { !$0.isFuture && $0.score == nil }) { hour in
                    if let left = proxy.position(forX: hour.interval.start),
                       let right = proxy.position(forX: hour.interval.end), right > left, bottom > top {
                        Path { path in
                            let height = bottom - top
                            for x in stride(from: -height, to: right - left, by: 7) {
                                path.move(to: CGPoint(x: x, y: height))
                                path.addLine(to: CGPoint(x: x + height, y: 0))
                            }
                        }
                        .stroke(DS.Color.textSecondary.opacity(0.25), lineWidth: 1)
                        .frame(width: right - left, height: bottom - top)
                        .clipped()
                        .offset(x: left, y: top)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in
                    guard (0..<frame.width).contains(tap.location.x),
                          let date: Date = proxy.value(atX: tap.location.x),
                          let hour = hours.first(where: { date >= $0.id && date < $0.interval.end }) else { return }
                    select(hour)
                })
            ChartUITestSurface(
                identifier: "stress-day-chart",
                label: String(localized: "Saved Scores and Workouts"),
                value: String(localized: "Use Select Time to read a saved hour.")
            )
        }
    }
}
