import Foundation

/// Evaluates any-of goals using only available evidence. Missing reads do not become zero.
struct SeasonalMissionEvaluator {
    static func evaluate(
        _ occurrence: SeasonalMissionOccurrence,
        evidence: SeasonalMissionEvidence,
        calendar: Calendar = .current
    ) -> SeasonalMissionProgress? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let launch = gregorian.date(from: DateComponents(year: 2027, month: 1, day: 1)),
              occurrence.year >= 2027, occurrence.end > max(occurrence.start, launch) else { return nil }
        let effectiveStart = max(occurrence.start, launch)
        return occurrence.definition.goals.compactMap { goal -> SeasonalMissionProgress? in
            guard goal.target.isFinite, goal.target > 0,
                  goal.minimumMinutesPerDay.map({ $0.isFinite && $0 >= 0 }) ?? true else { return nil }
            let value: Double
            switch goal.metric {
            case .workoutMinutes, .workoutMeters, .workoutDays:
                guard let workouts = evidence.workouts else { return nil }
                let filtered = deduplicated(workouts.filter {
                    $0.start >= effectiveStart && $0.start < occurrence.end
                        && (goal.activityTypes.isEmpty || goal.activityTypes.contains($0.activityType))
                })
                switch goal.metric {
                case .workoutMinutes:
                    value = mergedDuration(filtered.map {
                        DateInterval(start: $0.start, end: min(occurrence.end, $0.start.addingTimeInterval($0.duration)))
                    }) / 60
                case .workoutMeters:
                    value = filtered.reduce(0) { sum, workout in
                        guard let distance = workout.distanceMeters, distance.isFinite,
                              distance >= 0, distance <= 1_000_000 else { return sum }
                        // Distance cannot be accurately apportioned across the closing boundary.
                        guard workout.start.addingTimeInterval(workout.duration) <= occurrence.end else { return sum }
                        return sum + distance
                    }
                case .workoutDays:
                    let grouped = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.start) }
                    value = Double(grouped.filter { day, samples in
                        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: day) else { return false }
                        let intervals = samples.map {
                            DateInterval(start: $0.start, end: min(dayEnd, occurrence.end, $0.start.addingTimeInterval($0.duration)))
                        }
                        return mergedDuration(intervals) / 60 >= (goal.minimumMinutesPerDay ?? 0)
                    }.count)
                default: return nil
                }
            case .mindfulMinutes:
                guard let intervals = evidence.mindfulIntervals else { return nil }
                value = mergedDuration(intervals.compactMap {
                    guard $0.duration.isFinite, $0.duration > 0, $0.duration <= 86_400 else { return nil }
                    let start = max($0.start, effectiveStart), end = min($0.end, occurrence.end)
                    return end > start ? DateInterval(start: start, end: end) : nil
                }) / 60
            case .sleepDays:
                guard let dates = evidence.sleepDates else { return nil }
                value = Double(Set(dates.filter { $0 >= effectiveStart && $0 < occurrence.end }
                    .map { calendar.startOfDay(for: $0) }).count)
            }
            guard value.isFinite else { return nil }
            return SeasonalMissionProgress(goal: goal, value: value)
        }.max { $0.ratio < $1.ratio }
    }

    // Stable source-ID dedup plus same-type start proximity for local/HealthKit mirrors.
    // Prefer the longer record, then its distance, independent of query arrival order.
    private static func deduplicated(_ workouts: [SeasonalMissionWorkout]) -> [SeasonalMissionWorkout] {
        let valid = workouts.filter {
            !$0.id.isEmpty && $0.start.timeIntervalSinceReferenceDate.isFinite
                && $0.duration.isFinite && $0.duration > 0 && $0.duration <= 86_400
        }.sorted {
            if $0.duration != $1.duration { return $0.duration > $1.duration }
            if ($0.distanceMeters ?? 0) != ($1.distanceMeters ?? 0) {
                return ($0.distanceMeters ?? 0) > ($1.distanceMeters ?? 0)
            }
            return $0.id < $1.id
        }
        var result: [SeasonalMissionWorkout] = []
        var ids = Set<String>()
        for workout in valid {
            guard ids.insert(workout.id).inserted else { continue }
            let duplicate = result.contains {
                $0.activityType == workout.activityType
                    && abs($0.start.timeIntervalSince(workout.start)) < 120
                    && abs($0.duration - workout.duration) < 120
            }
            if !duplicate { result.append(workout) }
        }
        return result
    }

    private static func mergedDuration(_ intervals: [DateInterval]) -> TimeInterval {
        let sorted = intervals.sorted { $0.start < $1.start }
        guard var current = sorted.first else { return 0 }
        var result: TimeInterval = 0
        for interval in sorted.dropFirst() {
            if interval.start <= current.end {
                current = DateInterval(start: current.start, end: max(current.end, interval.end))
            } else {
                result += current.duration
                current = interval
            }
        }
        return result + current.duration
    }
}
