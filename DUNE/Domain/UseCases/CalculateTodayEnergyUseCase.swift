import Foundation

struct TodayEnergyEstimate {
    struct Point: Identifiable {
        let date: Date
        let percent: Int
        let segment: Int

        var id: Date { date }
    }

    let points: [Point]

    var latest: Point? { points.last }
}

/// A wellness estimate anchored to the longest completed sleep session of the selected day.
enum CalculateTodayEnergyUseCase {
    struct Sleep {
        let start: Date
        let end: Date
        let minutes: Double
    }

    private static let minimumSleepMinutes = 90.0
    private static let referenceSleepMinutes = 480.0
    private static let awakePointsPerHour = 3.0
    private static let workoutPointsPerMinute = 0.20
    private static let hour = 3_600.0

    static func execute(
        sleep: [Sleep], workouts: [DateInterval], dayStart: Date, through cutoff: Date
    ) -> TodayEnergyEstimate? {
        guard dayStart.timeIntervalSinceReferenceDate.isFinite,
              cutoff.timeIntervalSinceReferenceDate.isFinite,
              cutoff >= dayStart, cutoff.timeIntervalSince(dayStart) <= 48 * hour else { return nil }

        let anchor = sleep.filter { session in
            let elapsed = session.end.timeIntervalSince(session.start)
            return elapsed.isFinite && session.end >= dayStart && session.end <= cutoff
                && session.minutes.isFinite && (minimumSleepMinutes...1_440).contains(session.minutes)
                && session.minutes * 60 <= elapsed
        }.max {
            $0.minutes == $1.minutes ? $0.end < $1.end : $0.minutes < $1.minutes
        }
        guard let anchor else { return nil }

        let active = mergedWorkouts(workouts, after: anchor.end, through: cutoff)
        var dates = Set(active.flatMap { [$0.start, $0.end] })
        dates.formUnion([anchor.end, cutoff])
        var hourMark = anchor.end.addingTimeInterval(hour)
        while hourMark < cutoff {
            dates.insert(hourMark)
            hourMark = hourMark.addingTimeInterval(hour)
        }

        let startingPercent = min(100, 100 * anchor.minutes / referenceSleepMinutes)
        var completedSeconds = 0.0
        var workoutIndex = active.startIndex
        let points = dates.sorted().map { date in
            while workoutIndex < active.endIndex && active[workoutIndex].end <= date {
                completedSeconds += active[workoutIndex].duration
                workoutIndex += 1
            }
            let currentSeconds = workoutIndex < active.endIndex
                ? max(0, date.timeIntervalSince(active[workoutIndex].start)) : 0
            let awakeHours = date.timeIntervalSince(anchor.end) / hour
            let workoutMinutes = (completedSeconds + currentSeconds) / 60
            let remaining = startingPercent - awakeHours * awakePointsPerHour - workoutMinutes * workoutPointsPerMinute
            return TodayEnergyEstimate.Point(date: date, percent: Int(max(0, remaining).rounded()), segment: 0)
        }
        return TodayEnergyEstimate(points: points)
    }

    private static func mergedWorkouts(
        _ workouts: [DateInterval], after start: Date, through end: Date
    ) -> [DateInterval] {
        let clipped = workouts.compactMap { workout -> DateInterval? in
            guard workout.start.timeIntervalSinceReferenceDate.isFinite,
                  workout.end.timeIntervalSinceReferenceDate.isFinite else { return nil }
            let lower = max(start, workout.start)
            let upper = min(end, workout.end)
            return lower < upper ? DateInterval(start: lower, end: upper) : nil
        }.sorted { $0.start < $1.start }
        var merged: [DateInterval] = []
        for workout in clipped {
            if let last = merged.last, workout.start <= last.end {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, workout.end))
            } else {
                merged.append(workout)
            }
        }
        return merged
    }
}
