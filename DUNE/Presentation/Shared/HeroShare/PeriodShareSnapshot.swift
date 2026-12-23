import Foundation

/// Only the selected history window and its public, preformatted summary leave the detail screen.
struct PeriodShareSnapshot: Sendable {
    enum Kind: Sendable { case bar, stackedBar, line, area, range, point }

    struct Series: Sendable {
        let label: String
        let kind: Kind
        let points: [ChartDataPoint]
        let ranges: [RangeDataPoint]
        let isOverlay: Bool
        let category: HealthMetric.Category?
        let gapThreshold: TimeInterval?

        init(label: String, kind: Kind, points: [ChartDataPoint], ranges: [RangeDataPoint] = [],
             isOverlay: Bool = false, category: HealthMetric.Category? = nil, gapThreshold: TimeInterval? = nil) {
            self.label = label
            self.kind = kind
            self.points = points
            self.ranges = ranges
            self.isOverlay = isOverlay
            self.category = category
            self.gapThreshold = gapThreshold.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }

        /// Never join the line or its fill across a missing observation bucket.
        var segments: [[ChartDataPoint]] {
            guard let gapThreshold else { return [points] }
            var result: [[ChartDataPoint]] = []
            for point in points {
                if let prior = result.last?.last, point.date.timeIntervalSince(prior.date) <= gapThreshold {
                    result[result.count - 1].append(point)
                } else {
                    result.append([point])
                }
            }
            return result
        }

        fileprivate func clipped(to window: Range<Date>) -> Series? {
            let points = kind == .range ? [] : self.points.filter {
                window.contains($0.date) && $0.value.isFinite && (kind != .stackedBar || $0.value >= 0)
            }.sorted { $0.date < $1.date }
            let ranges = kind != .range ? [] : self.ranges.filter {
                window.contains($0.date) && $0.min.isFinite && $0.max.isFinite && $0.average.isFinite
                    && $0.min <= $0.average && $0.average <= $0.max
            }.sorted { $0.date < $1.date }
            guard !points.isEmpty || !ranges.isEmpty else { return nil }
            return Series(label: label, kind: kind, points: points, ranges: ranges,
                          isOverlay: isOverlay, category: category, gapThreshold: gapThreshold)
        }
    }

    let title: String
    let rangeLabel: String
    let basis: String
    let primaryLabel: String
    let primaryValue: String
    let unit: String
    let start: Date
    let end: Date
    let series: [Series]
    let facts: [HeroShareSnapshot.Fact]
    let comparison: String?
    let source: String?
    let notice: String?
    let markers: [Date]
    let preset: WavePreset
    let seriesAreSources: Bool

    init?(title: String, rangeLabel: String, basis: String, primaryLabel: String,
          primaryValue: String, unit: String, start: Date, end: Date, series: [Series],
          facts: [HeroShareSnapshot.Fact] = [], comparison: String? = nil,
          source: String? = nil, notice: String? = nil, preset: WavePreset = .today,
          seriesAreSources: Bool = false, markers: [Date] = []) {
        guard start < end, end.timeIntervalSince(start).isFinite else { return nil }
        let visible = series.compactMap { $0.clipped(to: start..<end) }
        guard visible.contains(where: { !$0.isOverlay }) else { return nil }
        self.title = title
        self.rangeLabel = rangeLabel
        self.basis = basis
        self.primaryLabel = primaryLabel
        self.primaryValue = primaryValue
        self.unit = unit
        self.start = start
        self.end = end
        self.series = visible
        self.facts = facts
        self.comparison = comparison
        self.source = source.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        self.notice = notice
        self.markers = markers.filter { $0 >= start && $0 < end }.sorted()
        self.preset = preset
        self.seriesAreSources = seriesAreSources
    }
}

enum PeriodShareLayout: CaseIterable, Hashable, Sendable {
    case complete, chart

    var label: LocalizedStringResource {
        switch self {
        case .complete: "Complete history"
        case .chart: "Chart focus"
        }
    }
}
