import SwiftUI

/// The plot uses elapsed time, including gaps, instead of distributing observations by array index.
struct PeriodShareChart: View {
    let snapshot: PeriodShareSnapshot
    let colors: [Color]
    let ink: Color
    let ground: Color
    @Environment(\.locale) private var locale

    private var duration: TimeInterval { snapshot.end.timeIntervalSince(snapshot.start) }

    private var domain: ClosedRange<Double> {
        var totals: [Date: Double] = [:]
        var values: [Double] = []
        for series in snapshot.series {
            if series.kind == .stackedBar {
                for point in series.points { totals[point.date, default: 0] += point.value }
            } else {
                values += series.points.map(\.value)
                values += series.ranges.flatMap { [$0.min, $0.max] }
            }
        }
        values += totals.values
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 0
        if snapshot.series.contains(where: { $0.kind == .bar || $0.kind == .stackedBar }) {
            if minimum == 0 && maximum == 0 { return 0...1 }
            return min(0, minimum)...max(0, maximum)
        }
        if minimum == maximum { return (minimum - 1)...(maximum + 1) }
        return minimum...maximum
    }

    var body: some View {
        let bounds = domain
        let duration = self.duration
        Canvas { context, size in
            let plot = CGRect(x: 52, y: 6, width: max(1, size.width - 65), height: max(1, size.height - 28))
            let span = bounds.upperBound - bounds.lowerBound
            guard span.isFinite, span > 0 else { return }
            let buckets = snapshot.series.flatMap { series -> [Date] in
                switch series.kind {
                case .bar, .stackedBar: series.points.map(\.date)
                case .range: series.ranges.map(\.date)
                default: []
                }
            }.sorted()
            // Sparse stacks need a common center and width even if a series skips some dates.
            let intervals = zip(buckets, buckets.dropFirst()).map { $1.timeIntervalSince($0) }.filter { $0 > 0 }
            let step = min(intervals.min() ?? duration, duration / Double(max(1, Set(buckets).count)))
            let width = buckets.isEmpty ? 0 : max(1, min(21, plot.width * (step / duration) * 0.65))
            func x(_ date: Date) -> CGFloat {
                let fraction = date.timeIntervalSince(snapshot.start) / duration
                return plot.minX + width / 2 + (plot.width - width) * fraction
            }
            func y(_ value: Double) -> CGFloat {
                plot.maxY - plot.height * ((value - bounds.lowerBound) / span)
            }
            func label(_ string: String, at point: CGPoint, anchor: UnitPoint) {
                let text = Text(verbatim: string).font(.system(size: 10, weight: .medium))
                    .foregroundColor(ink.opacity(0.75))
                context.draw(text, at: point, anchor: anchor)
            }

            for index in 0...2 {
                let value = bounds.lowerBound + span * (Double(index) / 2)
                let height = y(value)
                var rule = Path()
                rule.move(to: CGPoint(x: plot.minX, y: height))
                rule.addLine(to: CGPoint(x: plot.maxX, y: height))
                context.stroke(rule, with: .color(ink.opacity(0.18)), lineWidth: 0.8)
                label(axisValue(value, span: span), at: CGPoint(x: plot.minX - 7, y: height), anchor: .trailing)
            }

            let shortWeek = (6.5...7.5).contains(duration / 86_400)
            let tickCount = shortWeek ? 7 : 4
            for tick in 0..<tickCount {
                let date = snapshot.start.addingTimeInterval(duration * Double(tick) / Double(tickCount))
                let position = CGPoint(x: x(date), y: plot.maxY + 14)
                label(axisDate(date), at: position, anchor: .center)
            }

            for date in snapshot.markers {
                var marker = Path()
                marker.move(to: CGPoint(x: x(date), y: plot.minY))
                marker.addLine(to: CGPoint(x: x(date), y: plot.maxY))
                context.stroke(marker, with: .color(ink.opacity(0.65)),
                               style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            }

            var stack: [Date: Double] = [:]
            for (index, series) in snapshot.series.enumerated() {
                let color = colors[index]
                switch series.kind {
                case .bar, .stackedBar:
                    let stacked = series.kind == .stackedBar
                    for point in series.points {
                        let base = stacked ? stack[point.date, default: 0] : 0
                        if stacked {
                            guard point.value > 0 else { continue }
                            stack[point.date] = base + point.value
                        }
                        let top = y(base + point.value)
                        let bottom = y(base)
                        let height = max(stacked ? 0 : 1, abs(top - bottom))
                        let rect = CGRect(x: x(point.date) - width / 2,
                                          y: min(min(top, bottom), plot.maxY - height), width: width, height: height)
                        let fill = GraphicsContext.Shading.linearGradient(
                            Gradient(colors: [color, color.opacity(0.72)]),
                            startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)
                        )
                        let radius = stacked ? 0 : min(3, width / 2)
                        context.fill(Path(roundedRect: rect, cornerRadius: radius), with: fill)
                    }
                case .range:
                    for point in series.ranges {
                        let center = x(point.date)
                        let rect = CGRect(x: center - width / 2, y: y(point.max), width: width,
                                          height: max(1, y(point.min) - y(point.max)))
                        context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(color.opacity(0.5)))
                        let marker = CGRect(x: center - width / 2, y: y(point.average) - 1.5, width: width, height: 3)
                        context.fill(Path(roundedRect: marker, cornerRadius: 1.5), with: .color(color))
                    }
                case .line, .area, .point:
                    for segment in series.segments {
                        let points = segment.map { CGPoint(x: x($0.date), y: y($0.value)) }
                        draw(segment: points, series: series, color: color, plot: plot, context: &context)
                    }
                }
            }
        }
    }

    private func draw(segment points: [CGPoint], series: PeriodShareSnapshot.Series,
                      color: Color, plot: CGRect, context: inout GraphicsContext) {
        guard let first = points.first, let last = points.last else { return }
        if series.kind != .point {
            var line = Path()
            line.move(to: first)
            for position in points.dropFirst() { line.addLine(to: position) }
            if series.kind == .area {
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: plot.maxY))
                area.addLine(to: CGPoint(x: first.x, y: plot.maxY))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(
                    Gradient(colors: [color.opacity(0.35), color.opacity(0.04)]),
                    startPoint: CGPoint(x: 0, y: plot.minY), endPoint: CGPoint(x: 0, y: plot.maxY)
                ))
            }
            if series.isOverlay {
                context.stroke(line, with: .color(ground.opacity(0.86)), lineWidth: 4)
            }
            context.stroke(line, with: .color(color),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        if series.kind == .point || (!series.isOverlay && points.count <= 40) || points.count == 1 {
            for position in points {
                let dot = CGRect(x: position.x - 2.4, y: position.y - 2.4, width: 4.8, height: 4.8)
                context.fill(Path(ellipseIn: dot), with: .color(color))
            }
        }
    }

    private func axisDate(_ date: Date) -> String {
        let style: Date.FormatStyle
        switch duration / 86_400 {
        case ...1.1: style = .dateTime.hour()
        case ...32: style = .dateTime.day()
        default: style = .dateTime.month(.abbreviated)
        }
        return date.formatted(style.locale(locale))
    }

    private func axisValue(_ value: Double, span: Double) -> String {
        if snapshot.series.first?.category == .sleep {
            guard value >= Double(Int.min), value < Double(Int.max) else { return "—" }
            return value.hoursMinutesFormatted
        }
        if abs(value) >= 10_000 {
            return value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(locale))
        }
        return value.formatted(.number.precision(.fractionLength(0...(span < 1 ? 2 : 1))).locale(locale))
    }
}
