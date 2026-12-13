import Charts
import SwiftUI

struct TodayEnergyObservation: Identifiable {
    let row: TodayTimeline.Row
    let start: Date
    let end: Date
    let isSleep: Bool

    var id: String { row.id }

    init?(row: TodayTimeline.Row) {
        switch row.record {
        case .sleep(let sleep):
            start = sleep.start
            end = sleep.end
            isSleep = true
        case .workout(let item, _):
            start = item.date
            if let recordedEnd = item.workout?.endedAt,
               recordedEnd.timeIntervalSinceReferenceDate.isFinite, recordedEnd >= item.date {
                end = recordedEnd
            } else if item.workout == nil, let duration = item.record?.duration, (0...86_400).contains(duration) {
                end = item.date.addingTimeInterval(duration)
            } else {
                end = item.date
            }
            isSleep = false
        case .sleepTotal, .habit, .plan:
            return nil
        }
        self.row = row
    }
}

struct TodayEnergyChart: View {
    let window: TodayEnergyWindow
    let period: TodayEnergyWindow.Period?
    let observations: [TodayEnergyObservation]
    let samples: [HRVSample]
    let estimate: TodayEnergyEstimate?

    var body: some View {
        Chart {
            if let period {
                RectangleMark(
                    xStart: .value("Start", period.interval.start),
                    xEnd: .value("End", period.interval.end),
                    yStart: .value("Lower", -34),
                    yEnd: .value("Upper", estimate == nil ? 0 : 100)
                )
                .foregroundStyle(Color.accentColor.opacity(0.12))
            }
            RuleMark(x: .value("Midnight", window.midnight))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .foregroundStyle(.secondary)
            ForEach(observations) { observation in
                let lane = observation.isSleep ? -5 : -16
                let color = observation.isSleep ? DS.Color.sleep : DS.Color.activity
                let start = max(observation.start, window.interval.start)
                let end = min(observation.end, window.interval.end)
                if start == end {
                    PointMark(x: .value("Record Time", start), y: .value("Lane", lane))
                        .symbol(.square)
                        .symbolSize(30)
                        .foregroundStyle(color)
                } else {
                    RectangleMark(
                        xStart: .value("Start", start),
                        xEnd: .value("End", end),
                        yStart: .value("Lower", lane - 2),
                        yEnd: .value("Upper", lane + 2)
                    )
                    .cornerRadius(2)
                    .foregroundStyle(color.opacity(0.7))
                }
            }
            ForEach(Set(samples.map(\.date)).sorted(), id: \.self) { date in
                PointMark(x: .value("Record Time", date), y: .value("Lane", -27))
                    .symbol(.diamond)
                    .symbolSize(14)
                    .foregroundStyle(.secondary)
            }
            if let estimate {
                ForEach(estimate.points) { point in
                    LineMark(x: .value("Time", point.date), y: .value("Estimate", point.percent),
                             series: .value("Segment", point.segment))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                if let last = estimate.latest {
                    PointMark(x: .value("Time", last.date), y: .value("Estimate", last.percent))
                        .foregroundStyle(Color.accentColor)
                        .symbolSize(50)
                }
            }
        }
        .chartXScale(domain: window.interval.start...window.interval.end, range: .plotDimension(padding: 2))
        // Reserve space above the top label before clipping the chart bounds.
        .chartYScale(domain: -34...(estimate == nil ? 0 : 112))
        .chartYAxis {
            if estimate != nil {
                AxisMarks(values: [0, 50, 100]) { value in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel {
                        if let percent = value.as(Int.self) {
                            Text(percent, format: .number)
                                .foregroundStyle(Color.primary.opacity(0.8))
                        }
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: [window.midnight]) { value in
                AxisTick()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(date, format: .dateTime.hour().minute())
                            .foregroundStyle(Color.primary.opacity(0.8))
                    }
                }
            }
        }
        .frame(height: estimate == nil ? 106 : 200)
        .clipped()
        .accessibilityLabel(estimate == nil ? "Recorded Timeline" : "Energy Timeline")
        .accessibilityIdentifier("today-energy-chart")
    }
}

struct TodayEnergyMiniTrend: View {
    let estimate: TodayEnergyEstimate

    var body: some View {
        Chart(estimate.points) { point in
            LineMark(x: .value("Time", point.date), y: .value("Estimate", point.percent),
                     series: .value("Segment", point.segment))
            .foregroundStyle(Color.accentColor)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
        }
        .chartYScale(domain: 0...100)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 34)
        .padding(.horizontal, 2)
        .clipped()
        .accessibilityHidden(true)
    }
}
