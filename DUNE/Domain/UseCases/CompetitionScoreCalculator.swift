import Foundation

enum CompetitionScoreCalculator {
    /// Transient, source-checked evidence. Identifiers and samples never enter CompetitionScores.
    struct Workout: Sendable {
        let id: UUID
        var externalID: UUID?
        let interval: DateInterval
        let activeSeconds: TimeInterval
        var pauses: [DateInterval] = []
        var runningDistances: [CardioWorkoutDetail.DistanceSample] = []
        var distanceUnavailable = false
    }

    private struct Candidate {
        let workout: Workout
        let windows: [Window]
        let seconds: TimeInterval?

        // Activity identity and ordering do not depend on requesting or receiving distance samples.
        func precedes(_ other: Candidate) -> Bool {
            if workout.interval != other.workout.interval { return workout.interval < other.workout.interval }
            if workout.id != other.workout.id { return workout.id.uuidString < other.workout.id.uuidString }
            if workout.activeSeconds != other.workout.activeSeconds {
                return workout.activeSeconds < other.workout.activeSeconds
            }
            return workout.pauses.lexicographicallyPrecedes(other.workout.pauses)
        }

        func claim(in ids: inout Set<UUID>) -> Bool {
            guard !ids.contains(workout.id),
                  workout.externalID.map({ !ids.contains($0) }) ?? true else { return false }
            ids.insert(workout.id)
            if let externalID = workout.externalID { ids.insert(externalID) }
            return true
        }
    }

    static func scores(
        week: CompetitionWeek, now: Date, workouts: [Workout],
        events: Set<CompetitionEvent> = Set(CompetitionEvent.allCases)
    ) -> CompetitionScores {
        let includeRuns = events.contains(.fiveK) && !workouts.contains(where: \.distanceUnavailable)
        var candidates: [Candidate] = []
        for workout in workouts {
            let bounds = workout.interval
            guard now.timeIntervalSinceReferenceDate.isFinite,
                  bounds.start.timeIntervalSinceReferenceDate.isFinite,
                  bounds.end > week.start, bounds.start < week.end, bounds.end <= now,
                  bounds.duration > 0, bounds.duration <= 86_400,
                  workout.activeSeconds > 0, workout.activeSeconds <= bounds.duration else { continue }
            let active = activeIntervals(in: bounds, pauses: workout.pauses)
            let known = active.reduce(0) { $0 + $1.duration }
            let windows: [Window]
            if known <= workout.activeSeconds {
                windows = active.map { Window(interval: $0, missingTime: 0) }
            } else {
                // With unlocated pauses, they could all fall on either side of a scoring boundary.
                windows = [Window(interval: bounds, missingTime: bounds.duration - workout.activeSeconds)]
            }
            let seconds = includeRuns && abs(known - workout.activeSeconds) <= 1
                ? fastestRun(workout.runningDistances, active: active, week: week) : nil
            candidates.append(Candidate(workout: workout, windows: windows, seconds: seconds))
        }

        var activityIDs = Set<UUID>()
        var runIDs = Set<UUID>()
        var windows: [Window] = []
        var bestRun: TimeInterval?
        for candidate in candidates.sorted(by: { $0.precedes($1) }) {
            if events.contains(.weeklyActivity), candidate.claim(in: &activityIDs) {
                windows += candidate.windows
            }
            // A summary without a verified distance cannot consume a duplicate's 5K slot.
            if let seconds = candidate.seconds, candidate.claim(in: &runIDs) {
                bestRun = min(bestRun ?? seconds, seconds)
            }
        }
        windows.sort { $0.interval.end < $1.interval.end }
        let days = week.scoringDays.map { day in
            let seconds = minimumActiveSeconds(in: day, windows: windows)
            return CompetitionDay(
                date: day.start,
                points: seconds > 0 ? min(100, Int(seconds / 18)) : nil,
                activeMinutes: seconds > 0 ? Int(seconds / 60) : nil
            )
        }
        let total = days.reduce(0) { $0 + ($1.points ?? 0) }
        return CompetitionScores(
            week: week, days: days, activityPoints: total > 0 ? total : nil,
            fiveKSeconds: bestRun.map { Int(ceil($0)) }, updatedAt: now
        )
    }

    private static func activeIntervals(in bounds: DateInterval, pauses: [DateInterval]) -> [DateInterval] {
        var cursor = bounds.start
        var result: [DateInterval] = []
        for pause in pauses.sorted() where pause.duration > 0 {
            guard let overlap = bounds.intersection(with: pause) else { continue }
            if overlap.start > cursor { result.append(DateInterval(start: cursor, end: overlap.start)) }
            cursor = max(cursor, overlap.end)
        }
        if cursor < bounds.end { result.append(DateInterval(start: cursor, end: bounds.end)) }
        return result
    }

    private struct Window {
        let interval: DateInterval
        let missingTime: TimeInterval
    }

    /// Satisfy each window's minimum duration as late as possible so overlapping
    /// recordings can reuse the same seconds, even when their pause locations are unknown.
    private static func minimumActiveSeconds(in day: DateInterval, windows: [Window]) -> TimeInterval {
        var covered: [DateInterval] = []
        for window in windows {
            guard let range = day.intersection(with: window.interval) else { continue }
            var needed = range.duration - window.missingTime
            for prior in covered.reversed() {
                guard needed > 0, prior.end > range.start else { break }
                needed -= prior.end.timeIntervalSince(max(range.start, prior.start))
            }
            guard needed > 0 else { continue }
            var start = range.end.addingTimeInterval(-needed)
            while let prior = covered.last, prior.end >= start {
                start = start.addingTimeInterval(-prior.duration)
                covered.removeLast()
            }
            covered.append(DateInterval(start: max(start, day.start), end: range.end))
        }
        return covered.reduce(0) { $0 + $1.duration }
    }

    private typealias Sample = CardioWorkoutDetail.DistanceSample

    /// Allow timestamp precision differences of up to 10ms and recorded pauses.
    /// Elapsed time includes the gaps without crediting any unmeasured distance.
    private static func fastestRun(_ samples: [Sample], active: [DateInterval], week: CompetitionWeek) -> Double? {
        guard samples.count > 1 else { return nil }
        var index = 0
        var continuous: [Sample] = []
        var previousEnd: Date?
        var best: Double?
        for sample in samples.sorted(by: { $0.interval < $1.interval }) {
            let interval = sample.interval
            guard interval.duration > 0, interval.duration <= 60,
                  sample.meters.isFinite, sample.meters >= 0,
                  sample.meters / interval.duration <= 12.5 else { return nil }
            let previousIndex = index
            while index < active.count, interval.start >= active[index].end { index += 1 }
            guard index < active.count, interval.start >= active[index].start,
                  interval.end <= active[index].end else { return nil }
            guard interval.start >= week.start, interval.end <= week.end else { continue }
            if let previousEnd {
                guard previousEnd <= interval.start else { return nil }
                let bridgedPause = index == previousIndex + 1
                    && previousEnd == active[previousIndex].end && interval.start == active[index].start
                let timestampPrecision = max(previousEnd.timeIntervalSinceReferenceDate.ulp,
                                             interval.start.timeIntervalSinceReferenceDate.ulp)
                let gap = interval.start.timeIntervalSince(previousEnd)
                if gap > 0.01 + timestampPrecision && !bridgedPause {
                    best = fastestWindow(in: continuous, best: best)
                    continuous.removeAll(keepingCapacity: true)
                }
            }
            previousEnd = interval.end
            if sample.meters > 0 { continuous.append(sample) }
        }
        return fastestWindow(in: continuous, best: best)
    }

    /// With linear interpolation inside each short sample, an optimum starts
    /// or ends at a sample boundary. Scan both directions to test both cases.
    private static func fastestWindow(in samples: [Sample], best: Double?) -> Double? {
        var best = best
        for reversed in [false, true] {
            var left = 0
            var meters = 0.0
            func sample(_ index: Int) -> Sample {
                samples[reversed ? samples.count - 1 - index : index]
            }
            for right in samples.indices {
                let last = sample(right)
                meters += last.meters
                while meters >= 5_000, left <= right {
                    let first = sample(left)
                    let elapsed = reversed
                        ? first.interval.end.timeIntervalSince(last.interval.start)
                        : last.interval.end.timeIntervalSince(first.interval.start)
                    let seconds = elapsed - (meters - 5_000) / last.meters * last.interval.duration
                    if seconds >= 625 { best = min(best ?? seconds, seconds) }
                    meters -= first.meters
                    left += 1
                }
            }
        }
        return best
    }
}
