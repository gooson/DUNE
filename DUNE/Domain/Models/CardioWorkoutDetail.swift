import Foundation

enum CardioDetailMetric: String, Sendable {
    case pace, speed, heartRate, elevation, levels
}

enum CardioDetailSport: String, Sendable {
    case running, cycling, stairs

    init?(_ activity: WorkoutActivityType) {
        switch activity {
        case .running: self = .running
        case .cycling: self = .cycling
        case .stairClimbing, .stairStepper: self = .stairs
        default: return nil
        }
    }

    var metrics: [CardioDetailMetric] {
        switch self {
        case .running: [.pace, .heartRate, .elevation]
        case .cycling: [.speed, .heartRate, .elevation]
        case .stairs: [.levels, .heartRate]
        }
    }

    var preferenceKey: String { "com.dune.cardioDetail.firstMetric.\(rawValue)" }

    func metricOrder(first storedValue: String) -> [CardioDetailMetric] {
        guard let first = CardioDetailMetric(rawValue: storedValue), metrics.contains(first) else { return metrics }
        return [first] + metrics.filter { $0 != first }
    }

    var splitMeters: Double? {
        switch self {
        case .running: 1_000
        case .cycling: 5_000
        case .stairs: nil
        }
    }
}

struct CardioWorkoutDetail: Sendable {
    struct DistanceSample: Sendable {
        let interval: DateInterval
        let meters: Double
    }

    struct Segment: Equatable, Sendable {
        enum Kind: Sendable { case split, lap, interval }
        let kind: Kind
        let interval: DateInterval
        let activeSeconds: Double
        let meters: Double?
        let averageBPM: Double?

        var pace: Double? { meters.map { activeSeconds * 1_000 / $0 } }
        var speed: Double? { meters.map { $0 * 3.6 / activeSeconds } }
    }

    var workoutInterval: DateInterval?
    var distanceSamples: [DistanceSample] = []
    var distanceUnavailable = false
    var pauses: [DateInterval] = []
    var laps: [DateInterval] = []
    var intervals: [DateInterval] = []
    var route: [WorkoutRoutePoint] = []
    var sourceName: String?

    static func routeDistanceSamples(_ route: [WorkoutRoutePoint]) -> [DistanceSample] {
        zip(route, route.dropFirst()).compactMap { start, end in
            guard !end.startsNewSegment, end.timestamp > start.timestamp else { return nil }
            return DistanceSample(
                interval: DateInterval(start: start.timestamp, end: end.timestamp),
                meters: start.distance(to: end)
            )
        }
    }

    func segments(for sport: CardioDetailSport, heartRate: [HeartRateSample]) -> [Segment] {
        let measured = Self.nonoverlapping(distanceSamples)
        // A full-session total contains no timing for individual splits or events.
        let isWholeWorkoutTotal = measured.count == 1 && workoutInterval.map { workout in
            measured[0].interval.start.timeIntervalSince(workout.start) <= 1
                && workout.end.timeIntervalSince(measured[0].interval.end) <= 1
        } == true
        let usesRoute = measured.isEmpty || isWholeWorkoutTotal
        let distances = usesRoute ? Self.routeDistanceSamples(route) : measured
        let pauses = Self.mergedPauses(pauses)
        let heartRates = heartRate.sorted { $0.date < $1.date }

        var segments: [Segment] = []
        if let threshold = sport.splitMeters {
            segments += Self.splits(distances, threshold: threshold, pauses: pauses, breakAtGaps: usesRoute).compactMap {
                Self.segment(.split, $0.interval, meters: $0.meters, heartRate: heartRates, pauses: pauses)
            }
        }
        for (kind, events) in [(Segment.Kind.lap, laps), (.interval, intervals)] {
            for event in Set(events).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
                let first = distances.partitioningIndex { $0.interval.end > event.start }
                let overlap = distances[first...].prefix { $0.interval.start < event.end }
                let meters = overlap.reduce(0.0) { total, sample in
                    let active = Self.activeSeconds(sample.interval, pauses: pauses)
                    guard active > 0 else { return total }
                    return total + Self.activeSeconds(sample.interval.intersection(with: event), pauses: pauses)
                        / active * sample.meters
                }
                if let row = Self.segment(kind, event, meters: meters, heartRate: heartRates, pauses: pauses) {
                    segments.append(row)
                }
            }
        }
        return segments
    }

    /// Badge evidence uses actual multi-sample distance timing, never a whole-session total.
    /// A recording gap or pause breaks the continuous attempt. Partial splits are excluded.
    func badgeSegments(targetMeters: Double) -> [Segment] {
        guard targetMeters.isFinite, targetMeters > 0, let bounds = workoutInterval,
              bounds.duration.isFinite, bounds.duration > 0 else { return [] }
        let samples = Self.nonoverlapping(distanceSamples.filter {
            $0.interval.start >= bounds.start && $0.interval.end <= bounds.end
        })
        guard samples.count > 1 else { return [] }
        let pauses = Self.mergedPauses(pauses)
        var runs: [[DistanceSample]] = []
        var current: [DistanceSample] = []
        for sample in samples {
            // A sample spanning a pause cannot prove where its distance was accumulated.
            if pauses.contains(where: { ($0.intersection(with: sample.interval)?.duration ?? 0) > 0 }) {
                if !current.isEmpty { runs.append(current); current = [] }
                continue
            }
            if let previous = current.last, sample.interval.start > previous.interval.end {
                runs.append(current)
                current = []
            }
            current.append(sample)
        }
        if !current.isEmpty { runs.append(current) }
        return runs.flatMap { run in
            Self.splits(run, threshold: targetMeters, pauses: [], breakAtGaps: true)
                .filter { abs($0.meters - targetMeters) < 0.001 }
                .compactMap { Self.segment(.split, $0.interval, meters: $0.meters, heartRate: [], pauses: []) }
        }
    }

    /// Explicit lap/segment events only; generated distance splits are not recorded intervals.
    func badgeIntervals() -> [Segment] {
        guard let bounds = workoutInterval, bounds.duration > 0 else { return [] }
        let pauses = Self.mergedPauses(pauses)
        return Set(laps + intervals).sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }).compactMap { interval in
            guard interval.start >= bounds.start, interval.end <= bounds.end,
                  interval.duration.isFinite, interval.duration > 0 else { return nil }
            return Self.segment(.interval, interval, meters: 0, heartRate: [], pauses: pauses)
        }
    }

    private static func nonoverlapping(_ samples: [DistanceSample]) -> [DistanceSample] {
        var result: [DistanceSample] = []
        for sample in samples.sorted(by: {
            ($0.interval.start, $0.interval.end) < ($1.interval.start, $1.interval.end)
        }) {
            guard sample.meters.isFinite, (0...1_000_000).contains(sample.meters),
                  sample.interval.duration.isFinite, sample.interval.duration > 0,
                  sample.meters / sample.interval.duration <= 100,
                  result.last.map({ $0.interval.end <= sample.interval.start }) ?? true else { continue }
            result.append(sample)
        }
        return result
    }

    private static func splits(
        _ distances: [DistanceSample], threshold: Double, pauses: [DateInterval], breakAtGaps: Bool
    ) -> [DistanceSample] {
        var result: [DistanceSample] = []
        var splitStart: Date?
        var lastEnd: Date?
        var splitDistance = 0.0

        func appendPartial(endingAt end: Date?) {
            if splitDistance >= 1, let start = splitStart, let end, end > start {
                result.append(DistanceSample(interval: DateInterval(start: start, end: end), meters: splitDistance))
            }
        }

        for sample in distances {
            if breakAtGaps, let lastEnd, sample.interval.start > lastEnd {
                appendPartial(endingAt: lastEnd)
                splitStart = nil
                splitDistance = 0
            }
            let active = activeSeconds(sample.interval, pauses: pauses)
            guard active > 0 else { continue }
            if splitStart == nil { splitStart = sample.interval.start }
            lastEnd = sample.interval.end

            // Interpolate over active time so a pause cannot move the split forward.
            var consumed = 0.0
            while let start = splitStart, sample.meters > consumed,
                  splitDistance + sample.meters - consumed >= threshold {
                consumed += threshold - splitDistance
                let end = min(sample.interval.end, activeBoundary(
                    from: sample.interval.start, activeSeconds: active * consumed / sample.meters, pauses: pauses
                ))
                if end > start {
                    result.append(DistanceSample(interval: DateInterval(start: start, end: end), meters: threshold))
                }
                splitStart = end
                splitDistance = 0
            }
            splitDistance += sample.meters - consumed
        }
        appendPartial(endingAt: lastEnd)
        return result
    }

    private static func segment(
        _ kind: Segment.Kind, _ interval: DateInterval, meters: Double,
        heartRate: [HeartRateSample], pauses: [DateInterval]
    ) -> Segment? {
        let duration = activeSeconds(interval, pauses: pauses)
        guard duration > 0 else { return nil }
        let first = heartRate.partitioningIndex { $0.date >= interval.start }
        let end = heartRate.partitioningIndex { $0.date >= interval.end }
        let readings = heartRate[first..<end].filter { sample in
            sample.bpm.isFinite && (20...300).contains(sample.bpm)
                && !pauses.contains { $0.start <= sample.date && sample.date < $0.end }
        }
        let average = readings.isEmpty ? nil : readings.reduce(0) { $0 + $1.bpm } / Double(readings.count)
        return Segment(
            kind: kind, interval: interval, activeSeconds: duration,
            meters: meters > 0 ? meters : nil, averageBPM: average
        )
    }

    private static func mergedPauses(_ pauses: [DateInterval]) -> [DateInterval] {
        var merged: [DateInterval] = []
        for pause in pauses.sorted() where pause.duration > 0 {
            if let last = merged.last, last.end >= pause.start {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, pause.end))
            } else {
                merged.append(pause)
            }
        }
        return merged
    }

    private static func activeSeconds(_ interval: DateInterval?, pauses: [DateInterval]) -> Double {
        guard let interval else { return 0 }
        let first = pauses.partitioningIndex { $0.end > interval.start }
        let overlap = pauses[first...].prefix { $0.start < interval.end }
        return max(0, interval.duration - overlap.reduce(0) {
            $0 + (interval.intersection(with: $1)?.duration ?? 0)
        })
    }

    private static func activeBoundary(from start: Date, activeSeconds: Double, pauses: [DateInterval]) -> Date {
        var end = start.addingTimeInterval(activeSeconds)
        for pause in pauses where pause.end > start && pause.start < end {
            end = end.addingTimeInterval(pause.end.timeIntervalSince(max(start, pause.start)))
        }
        return end
    }
}

private extension Array {
    func partitioningIndex(where isInSuffix: (Element) -> Bool) -> Int {
        var lower = startIndex
        var upper = endIndex
        while lower < upper {
            let middle = lower + (upper - lower) / 2
            if isInSuffix(self[middle]) { upper = middle } else { lower = middle + 1 }
        }
        return lower
    }
}
