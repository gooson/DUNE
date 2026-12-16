import Foundation

/// A value-only projection of evidence already accepted by the Today timeline.
struct TodayInsight: Sendable {
    struct Workout: Identifiable, Equatable, Sendable {
        let id: String
        let title: String
        let start: Date
        let end: Date?
        let duration: TimeInterval?
        let distance: Double?
        let source: String?
        var estimatesEnd = false
    }

    struct Completion: Equatable, Sendable {
        let start: Date
        let end: Date
    }

    struct Activity: Equatable, Sendable {
        let workouts: [Workout]
        let steps: Double?
        let totalDuration: TimeInterval?
        let partial: Bool
    }

    enum Focus: Equatable, Sendable {
        case sleep
        case pending(Completion)
        case workout(Workout)
        case activity(Activity)
    }

    static func focus(
        day: Date,
        now: Date,
        calendar: Calendar,
        workouts: [Workout],
        completion: Completion?,
        steps: Double?,
        partial: Bool
    ) -> Focus {
        guard let selectedDay = calendar.dateInterval(of: .day, for: day),
              let currentDay = calendar.dateInterval(of: .day, for: now),
              selectedDay.start == currentDay.start else { return .sleep }

        // A record belongs to the day on which it ended. Never promote an
        // imported future record or a row without an established end time.
        let confirmed = confirmedWorkouts(day: selectedDay, asOf: now, workouts: workouts)

        let validCompletion: Completion? = {
            guard let completion,
                  completion.start <= completion.end,
                  completion.end <= now,
                  completion.end >= selectedDay.start, completion.end < selectedDay.end else { return nil }
            return completion
        }()

        let recentCutoff = now.addingTimeInterval(-60 * 60)
        if let signal = validCompletion, signal.end >= recentCutoff {
            // The same session can arrive after an unrelated timeline record.
            // A later, distinct session can supersede the older signal.
            let matching = confirmed.last {
                abs($0.start.timeIntervalSince(signal.start)) <= 30
                    && abs(($0.end ?? $0.start).timeIntervalSince(signal.end)) <= 5 * 60
            }
            let newer = confirmed.last { $0.start >= signal.end && ($0.end ?? $0.start) > signal.end }
            if let newer, let end = newer.end, end > (matching?.end ?? signal.end) {
                return .workout(newer)
            }
            if let matching { return .workout(matching) }
            return .pending(signal)
        }

        if let latest = confirmed.last, let end = latest.end, end >= recentCutoff {
            return .workout(latest)
        }

        if calendar.component(.hour, from: now) >= 17 {
            return .activity(activity(day: day, asOf: now, calendar: calendar,
                                      workouts: workouts, steps: steps, partial: partial))
        }
        return .sleep
    }

    static func activity(day: Date, asOf: Date, calendar: Calendar,
                         workouts: [Workout], steps: Double?, partial: Bool) -> Activity {
        let confirmed = calendar.dateInterval(of: .day, for: day).map {
            confirmedWorkouts(day: $0, asOf: asOf, workouts: workouts, includesUntimedEnds: true)
        } ?? []
        let durationValues = confirmed.compactMap(\.duration).filter { $0.isFinite && $0 > 0 }
        let total = durationValues.isEmpty ? nil : durationValues.reduce(0, +)
        let validTotal = total.flatMap { $0.isFinite ? $0 : nil }
        let validSteps = steps.flatMap { $0.isFinite && (0...200_000).contains($0) ? $0 : nil }
        return Activity(workouts: confirmed, steps: validSteps, totalDuration: validTotal,
                        partial: partial || durationValues.count < confirmed.count)
    }

    private static func confirmedWorkouts(day: DateInterval, asOf: Date,
                                          workouts: [Workout], includesUntimedEnds: Bool = false) -> [Workout] {
        workouts.compactMap { workout -> (workout: Workout, end: Date)? in
            let end = workout.end ?? (includesUntimedEnds ? workout.start : .distantFuture)
            guard workout.start <= end, end <= asOf,
                  end >= day.start, end < day.end else { return nil }
            return (workout, end)
        }.sorted { lhs, rhs in
            lhs.end == rhs.end ? lhs.workout.id < rhs.workout.id : lhs.end < rhs.end
        }.map(\.workout)
    }
}
