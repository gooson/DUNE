import Foundation

/// Estimates workout load in weighted active minutes. The same inputs and units
/// are used for individual contributions, the daily sum, and the historical band.
enum DailyWorkoutLoadService {
    static let historyDays = 28
    static let requiredWorkoutDays = 7

    enum Visibility: Sendable, Equatable {
        case observed
        case unconfirmed
        case unavailable
        case failed
    }

    enum Source: Sendable, Equatable {
        case recordedZones
        case averageHeartRate
        case recordedEffort
        case missingIntensity
        case missingDuration
    }

    struct Workout: Sendable {
        let id: String
        let name: String
        let startedAt: Date
        let duration: TimeInterval?
        var zoneSeconds: [TimeInterval]? = nil
        var averageHeartRate: Double? = nil
        var effort: Double? = nil
        var endedAt: Date? = nil
        var originName: String? = nil
    }

    struct Contribution: Identifiable, Sendable {
        let workout: Workout
        let source: Source
        let load: Double?
        var id: String { workout.id }
    }

    struct Recovery: Sendable {
        let score: Int
        let evaluatedAt: Date
        let sleepMinutes: Double
        let sleepDate: Date
    }

    enum Total: Sendable, Equatable {
        case complete(Double)
        case partial(Double)
        case noWorkouts
        case missingIntensity
        case unobserved

        var value: Double? {
            switch self {
            case .complete(let value), .partial(let value): value
            case .noWorkouts: 0
            case .missingIntensity, .unobserved: nil
            }
        }
    }

    struct Snapshot: Sendable {
        let total: Total
        let visibility: Visibility
        let contributions: [Contribution]
        let baselineDays: Int
        let baselineMedian: Double?
        let recovery: Recovery?
        let range: ClosedRange<Double>?
    }

    static func historyStart(reference: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: reference)
        let earlier = calendar.date(byAdding: .day, value: -historyDays, to: today) ?? today
        return calendar.startOfDay(for: earlier)
    }

    static func estimate(
        workouts: [Workout],
        visibility: Visibility,
        recovery: Recovery?,
        reference: Date,
        calendar: Calendar
    ) -> Snapshot {
        let today = calendar.startOfDay(for: reference)
        let start = historyStart(reference: reference, calendar: calendar)
        let available = workouts.filter { workout in
            start <= workout.startedAt && workout.startedAt <= reference
                && (workout.endedAt.map { end in workout.startedAt <= end && end <= reference } ?? true)
        }
        let daily = Dictionary(grouping: available) { calendar.startOfDay(for: $0.startedAt) }
        let contributions = (daily[today] ?? []).sorted {
            if $0.startedAt == $1.startedAt { return $0.id < $1.id }
            return $0.startedAt < $1.startedAt
        }.map(contribution)
        let completeHistory = daily.compactMap { day, workouts -> Double? in
            guard day < today else { return nil }
            let values = workouts.compactMap { contribution($0).load }
            guard values.count == workouts.count else { return nil }
            return values.reduce(0, +)
        }.sorted()

        let median = completeHistory.count >= requiredWorkoutDays ? quantile(0.5, sorted: completeHistory) : nil
        let currentRecovery = recovery.flatMap { input -> Recovery? in
            guard today <= input.evaluatedAt, input.evaluatedAt <= reference,
                  today <= input.sleepDate, input.sleepDate <= reference,
                  (0...100).contains(input.score), input.sleepMinutes > 0,
                  input.sleepMinutes <= 1440 else { return nil }
            return input
        }
        let range: ClosedRange<Double>?
        if let median, let currentRecovery, visibility != .failed {
            let adjustment = 0.5 + Double(currentRecovery.score) / 200
            range = (median * adjustment)...(quantile(0.75, sorted: completeHistory) * adjustment)
        } else {
            range = nil
        }

        return Snapshot(
            total: total(contributions: contributions, visibility: visibility),
            visibility: visibility,
            contributions: contributions,
            baselineDays: completeHistory.count,
            baselineMedian: median,
            recovery: currentRecovery,
            range: range
        )
    }

    static func contribution(_ workout: Workout) -> Contribution {
        guard let duration = workout.duration, duration > 0, duration <= 86_400 else {
            return Contribution(workout: workout, source: .missingDuration, load: nil)
        }
        let minutes = duration / 60
        if let zones = workout.zoneSeconds, zones.count == 5,
           zones.allSatisfy({ $0.isFinite && $0 >= 0 }) {
            let coverage = zones.reduce(0, +)
            if (duration * 0.8...duration * 1.05).contains(coverage) {
                let weighted = zones.enumerated().reduce(0.0) { sum, item in
                    sum + item.element * Double(item.offset + 1) / 5
                }
                return Contribution(workout: workout, source: .recordedZones, load: minutes * weighted / coverage)
            }
        }
        if let bpm = workout.averageHeartRate, (20...300).contains(bpm) {
            let fraction = min(1, bpm / HeartRateZoneCalculator.defaultMaxHR)
            let zone = HeartRateZone.Zone.zone(forFraction: fraction) ?? .zone1
            return Contribution(workout: workout, source: .averageHeartRate, load: minutes * Double(zone.rawValue) / 5)
        }
        if let effort = workout.effort, (1...10).contains(effort) {
            return Contribution(workout: workout, source: .recordedEffort, load: minutes * effort / 10)
        }
        return Contribution(workout: workout, source: .missingIntensity, load: nil)
    }

    private static func total(contributions: [Contribution], visibility: Visibility) -> Total {
        if contributions.isEmpty {
            return visibility == .observed ? .noWorkouts : .unobserved
        }
        let values = contributions.compactMap(\.load)
        guard !values.isEmpty else { return .missingIntensity }
        let sum = values.reduce(0, +)
        return visibility == .observed && values.count == contributions.count ? .complete(sum) : .partial(sum)
    }

    private static func quantile(_ fraction: Double, sorted: [Double]) -> Double {
        let index = Double(sorted.count - 1) * fraction
        let lower = Int(index)
        let upper = min(lower + 1, sorted.count - 1)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (index - Double(lower))
    }
}
