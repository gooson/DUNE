import Foundation

/// A single daily sample point for vital sign trends.
struct DailySample: Sendable, Hashable {
    let date: Date
    let value: Double
}

/// A single daily sleep sample with duration in minutes.
struct SleepDailySample: Sendable, Hashable {
    let date: Date
    let minutes: Double
}

extension Array where Element == SleepDailySample {
    func sleepMinutesByDay(calendar: Calendar) -> [Date: Double] {
        reduce(into: [:]) { values, sample in
            guard NightSleepInsights.Vital.Kind.sleepDuration.accepts(sample.minutes) else { return }
            values[calendar.startOfDay(for: sample.date)] = sample.minutes
        }
    }
}
