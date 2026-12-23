import Foundation

enum CompetitionScoreCalculator {
    static func strengthScore(
        week: CompetitionWeek, now: Date, records: [CompetitionStrengthScore.Contribution]
    ) -> CompetitionStrengthScore? {
        guard now.timeIntervalSinceReferenceDate.isFinite else { return nil }
        var uniqueRecords: [UUID: CompetitionStrengthScore.Contribution] = [:]
        var seenSets: [UUID: CompetitionStrengthScore.WeightedSet] = [:]
        var contributions: [CompetitionStrengthScore.Contribution] = []
        let eligible = records.filter { $0.date >= week.start && $0.date < week.end && $0.date <= now }
        for record in eligible.sorted(by: {
            if $0.date != $1.date { return $0.date < $1.date }
            return $0.id.uuidString < $1.id.uuidString
        }) {
            let validSets = record.sets.filter { set in
                set.weightKg.isFinite && set.weightKg > 0 && set.weightKg <= 500
                    && (1...1000).contains(set.reps)
            }
            guard !validSets.isEmpty else { continue }
            if let prior = uniqueRecords[record.id] {
                guard prior.date == record.date, Set(prior.sets) == Set(validSets) else { return nil }
                continue
            }
            uniqueRecords[record.id] = .init(id: record.id, date: record.date, exerciseName: record.exerciseName, sets: validSets)
            var sets: [CompetitionStrengthScore.WeightedSet] = []
            for set in validSets {
                if let prior = seenSets[set.id] {
                    guard prior == set else { return nil }
                    continue
                }
                seenSets[set.id] = set
                sets.append(set)
            }
            guard !sets.isEmpty else { continue }
            contributions.append(.init(id: record.id, date: record.date, exerciseName: record.exerciseName, sets: sets))
        }
        let total = contributions.reduce(0.0) { $0 + $1.volumeKg }
        guard total.isFinite, total <= Double(CompetitionEvent.ironTotal.maximumScore) else { return nil }
        let kilograms = Int(total.rounded())
        return CompetitionStrengthScore(contributions: contributions, kilograms: total > 0 ? kilograms : nil)
    }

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
            let seconds = includeRuns && workout.activeSeconds >= 400
                ? fastestRun(workout.runningDistances, active: active, week: week, activeSeconds: workout.activeSeconds) : nil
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
        let observed = events.subtracting([.ironTotal])
        return CompetitionScores(
            week: week, days: days, activityPoints: total > 0 ? total : nil,
            fiveKSeconds: bestRun.map { Int(ceil($0)) }, updatedAt: now,
            previewedEvents: includeRuns ? observed : observed.subtracting([.fiveK])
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

    /// A completed workout defines the attempt. Every gap (including an unlocated pause)
    /// costs elapsed time; only measured, nonoverlapping distances advance the attempt.
    private static func fastestRun(
        _ samples: [Sample], active: [DateInterval], week: CompetitionWeek, activeSeconds: TimeInterval
    ) -> Double? {
        let valid = samples.filter { sample in
            let interval = sample.interval
            return interval.duration > 0 && interval.duration <= 60
                && sample.meters.isFinite && sample.meters > 0 && sample.meters / interval.duration <= 12.5
                && interval.start >= week.start && interval.end <= week.end
        }
        var measured: [Sample] = []
        var activeIndex = 0
        for sample in valid.sorted(by: {
            if $0.interval != $1.interval { return $0.interval < $1.interval }
            return $0.meters < $1.meters
        }) {
            let interval = sample.interval
            while activeIndex < active.count, interval.start >= active[activeIndex].end { activeIndex += 1 }
            guard activeIndex < active.count, interval.start >= active[activeIndex].start,
                  interval.end <= active[activeIndex].end else { continue }
            // Condensed and imported data can contain duplicate or overlapping entries.
            // Keep one measured interval, never credit the overlapping distance twice.
            guard measured.last.map({ $0.interval.end <= interval.start }) ?? true else { continue }
            measured.append(sample)
        }
        guard measured.count > 1,
              measured.reduce(0, { $0 + $1.meters }) <= activeSeconds * 12.5 else { return nil }
        return fastestWindow(in: measured)
    }

    /// With linear interpolation inside each short sample, an optimum starts
    /// or ends at a sample boundary. Scan both directions to test both cases.
    private static func fastestWindow(in samples: [Sample]) -> Double? {
        var best: Double?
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
