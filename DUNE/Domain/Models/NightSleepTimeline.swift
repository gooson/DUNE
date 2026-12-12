import Foundation

/// A single recorded night, partitioned into non-overlapping intervals.
/// A nil stage represents time without a sleep-analysis sample, not measured wakefulness.
struct NightSleepTimeline: Sendable {
    struct Segment: Identifiable, Sendable {
        var id: Date { start }
        let start: Date
        let end: Date
        let stage: SleepStage.Stage?
        let sourceName: String?

        var duration: TimeInterval { end.timeIntervalSince(start) }
    }

    let segments: [Segment]
    let start: Date
    let end: Date

    var sleepDuration: TimeInterval {
        segments.filter { $0.stage != nil && $0.stage != .awake }
            .reduce(0) { $0 + $1.duration }
    }

    var awakeDuration: TimeInterval {
        segments.filter { $0.stage == .awake }.reduce(0) { $0 + $1.duration }
    }

    var gapDuration: TimeInterval {
        segments.filter { $0.stage == nil }.reduce(0) { $0 + $1.duration }
    }

    init?(stages: [SleepStage]) {
        let valid = stages.filter {
            $0.startDate.timeIntervalSinceReferenceDate.isFinite
                && $0.endDate.timeIntervalSinceReferenceDate.isFinite
                && $0.startDate < $0.endDate
        }
        guard !valid.isEmpty else { return nil }

        let boundaries = Array(Set(valid.flatMap { [$0.startDate, $0.endDate] })).sorted()
        var result: [Segment] = []

        for index in 0..<(boundaries.count - 1) {
            let intervalStart = boundaries[index]
            let intervalEnd = boundaries[index + 1]
            guard intervalStart < intervalEnd else { continue }

            // A stage transition may overlap another sample. Measured awake takes
            // precedence; a specific sleep stage takes precedence over unspecified.
            // Remaining ties use the later start, then stable stage/source ordering.
            let selected = valid.filter {
                $0.startDate < intervalEnd && $0.endDate > intervalStart
            }.sorted { lhs, rhs in
                let lhsPriority = Self.priority(lhs.stage)
                let rhsPriority = Self.priority(rhs.stage)
                if lhsPriority != rhsPriority { return lhsPriority > rhsPriority }
                if lhs.startDate != rhs.startDate { return lhs.startDate > rhs.startDate }
                if lhs.endDate != rhs.endDate { return lhs.endDate < rhs.endDate }
                if lhs.stage.rawValue != rhs.stage.rawValue {
                    return lhs.stage.rawValue < rhs.stage.rawValue
                }
                return (lhs.sourceName ?? "") < (rhs.sourceName ?? "")
            }.first

            let stage = selected?.stage
            let sourceName = selected?.sourceName
            if let last = result.last,
               last.end == intervalStart,
               last.stage == stage,
               last.sourceName == sourceName {
                result[result.count - 1] = Segment(
                    start: last.start,
                    end: intervalEnd,
                    stage: stage,
                    sourceName: sourceName
                )
            } else {
                result.append(Segment(
                    start: intervalStart,
                    end: intervalEnd,
                    stage: stage,
                    sourceName: sourceName
                ))
            }
        }

        guard let first = result.first, let last = result.last else { return nil }
        segments = result
        start = first.start
        end = last.end
    }

    /// Treat long unrecorded pauses as a boundary between sleep episodes.
    /// Measured awakenings stay inside the episode, regardless of duration.
    static func primary(stages: [SleepStage]) -> Self? {
        guard let overnight = Self(stages: stages) else { return nil }
        let separation: TimeInterval = 90 * 60
        var episodes: [[Segment]] = [[]]
        for segment in overnight.segments {
            if segment.stage == nil, segment.duration > separation {
                episodes.append([])
            } else {
                episodes[episodes.count - 1].append(segment)
            }
        }
        return episodes.compactMap { segments -> Self? in
            let isSleep: (Segment) -> Bool = { $0.stage != nil && $0.stage != .awake }
            guard let first = segments.firstIndex(where: isSleep),
                  let last = segments.lastIndex(where: isSleep) else { return nil }
            return Self(segments: Array(segments[first...last]))
        }.max { lhs, rhs in
            if lhs.sleepDuration == rhs.sleepDuration { return lhs.end < rhs.end }
            return lhs.sleepDuration < rhs.sleepDuration
        }
    }

    private init(segments: [Segment]) {
        self.segments = segments
        start = segments[0].start
        end = segments[segments.count - 1].end
    }

    private static func priority(_ stage: SleepStage.Stage) -> Int {
        switch stage {
        case .awake: 3
        case .unspecified: 1
        case .core, .deep, .rem: 2
        }
    }
}
