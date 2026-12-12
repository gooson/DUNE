import Foundation

/// A local day's saved evaluations and independently recorded activity.
struct CumulativeStressDay {
    enum Read<Value: Sendable>: Sendable {
        case loaded(Value)
        case unavailable
        case failed

        var value: Value? {
            if case .loaded(let value) = self { value } else { nil }
        }

        var didFail: Bool {
            if case .failed = self { true } else { false }
        }
    }

    struct SavedScore: Sendable {
        let date: Date
        let value: Double
    }

    struct Workout: Identifiable, Sendable {
        let id: UUID
        let name: String
        let interval: DateInterval
        let source: String?
    }

    struct Hour: Identifiable {
        let index: Int
        let interval: DateInterval
        let score: Double?
        let isFuture: Bool
        var id: Date { interval.start }
        var midpoint: Date { interval.start.addingTimeInterval(interval.duration / 2) }
    }

    let reference: Date
    let hours: [Hour]
    let scores: Read<[SavedScore]>
    let workouts: Read<[Workout]>
    let hrv: Read<[VitalSourceRecord]>
    let windowSize = 6

    var latest: Hour? { hours.last { $0.score != nil } }
    var windowCount: Int { (hours.count + windowSize - 1) / windowSize }
    var initialHour: Hour? { latest ?? hours.last { !$0.isFuture } }

    init(
        day: DateInterval,
        reference: Date,
        calendar: Calendar,
        scores: Read<[SavedScore]>,
        workouts: Read<[Workout]>,
        hrv: Read<[VitalSourceRecord]>
    ) {
        self.reference = reference
        self.scores = scores
        self.workouts = workouts
        self.hrv = hrv
        let values = Dictionary(
            (scores.value ?? []).compactMap { entry -> (Date, Double)? in
                guard (0...100).contains(entry.value), entry.date <= reference,
                      let hour = calendar.dateInterval(of: .hour, for: entry.date)?.start else { return nil }
                return (hour, entry.value)
            },
            uniquingKeysWith: { first, _ in first }
        )
        var result: [Hour] = []
        var start = day.start
        while start < day.end,
              let boundary = calendar.dateInterval(of: .hour, for: start),
              boundary.end > start {
            let end = min(boundary.end, day.end)
            result.append(Hour(
                index: result.count, interval: DateInterval(start: start, end: end),
                score: values[boundary.start], isFuture: start > reference
            ))
            start = end
        }
        hours = result
    }

    func window(_ index: Int) -> ArraySlice<Hour> {
        hours.dropFirst(index * windowSize).prefix(windowSize)
    }

    func workouts(overlapping interval: DateInterval) -> [Workout] {
        (workouts.value ?? []).filter { Self.overlap($0.interval, interval) != nil }
    }

    func latestHRV(in hour: Hour) -> VitalSourceRecord? {
        (hrv.value ?? []).filter {
            $0.start >= hour.interval.start && $0.start < hour.interval.end && $0.start <= reference
        }.max { first, second in
            if first.start != second.start { return first.start < second.start }
            if first.end != second.end { return first.end < second.end }
            if first.source != second.source { return first.source > second.source }
            return first.value < second.value
        }
    }

    static func overlap(_ lhs: DateInterval, _ rhs: DateInterval) -> DateInterval? {
        let start = max(lhs.start, rhs.start)
        let end = min(lhs.end, rhs.end)
        guard start < end else { return nil }
        return DateInterval(start: start, end: end)
    }
}
