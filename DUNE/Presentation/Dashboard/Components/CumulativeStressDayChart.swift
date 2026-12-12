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

        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text("Points")
                .font(.caption2)
                .foregroundStyle(DS.Color.textSecondary)
                .accessibilityHidden(true)
            chart(domain: domain, laneSize: laneSize, laneBase: laneBase, visibleWorkouts: visibleWorkouts)
                .frame(height: height)
        }
    }

    private func chart(
        domain: ClosedRange<Double>, laneSize: Double, laneBase: Double,
        visibleWorkouts: [CumulativeStressDay.Workout]
    ) -> some View {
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
            AxisMarks(position: .leading, values: yTicks(domain) + [laneBase + laneSize * 0.325]) { tick in
                if let value = tick.as(Double.self), value < domain.lowerBound {
                    AxisValueLabel {
                        Image(systemName: "figure.walk")
                            .font(.caption2)
                            .foregroundStyle(DS.Color.activity)
                            .accessibilityHidden(true)
                    }
                } else {
                    AxisGridLine()
                    AxisValueLabel()
                }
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

    private var windowStatus: LocalizedStringKey? {
        guard !hours.contains(where: { $0.score != nil }) else { return nil }
        if hours.allSatisfy(\.isFuture) { return "Upcoming Hours" }
        switch day.scores {
        case .loaded: return "No Saved Score"
        case .unavailable: return "Saved Scores Unavailable"
        case .failed: return "Saved Scores Could Not Load"
        }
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
            if let status = windowStatus {
                Text(status)
                    .font(.caption.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(DS.Spacing.xs)
                    .background(DS.Color.cardBackground, in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .frame(maxWidth: max(0, frame.width - 2 * DS.Spacing.sm))
                    .position(x: frame.width / 2, y: frame.height * 0.39)
                    .allowsHitTesting(false)
            }
            ChartUITestSurface(
                identifier: "stress-day-chart",
                label: String(localized: "Saved Scores and Workouts"),
                value: String(localized: "Use Select Time to read a saved hour.")
            )
            .allowsHitTesting(false)
            if let score = selected.score,
               let x = proxy.position(forX: selected.midpoint),
               let y = proxy.position(forY: score) {
                Text(score.formattedWithSeparator())
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .padding(.horizontal, DS.Spacing.xs)
                    .padding(.vertical, DS.Spacing.xxs)
                    .background(DS.Color.cardBackground, in: Capsule())
                    .fixedSize()
                    .position(x: x, y: max(y - 13, 0))
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            // Use the same plot positions as the marks for native tap targets, including DST hours.
            ForEach(hours) { hour in
                if let start = proxy.position(forX: hour.interval.start),
                   let end = proxy.position(forX: hour.interval.end), end > start {
                    Button {
                        select(hour)
                    } label: {
                        Rectangle().fill(.clear)
                            .frame(width: end - start, height: frame.height)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: (start + end) / 2, y: frame.height / 2)
                    .accessibilityHidden(true)
                }
            }
        }
    }
}
