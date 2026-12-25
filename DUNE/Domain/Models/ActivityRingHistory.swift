import Foundation

struct ActivityRingDay: Sendable, Equatable {
    struct Reading: Sendable, Equatable {
        let value: Double
        let goal: Double

        init?(_ value: Double, _ goal: Double?) {
            guard let goal, goal.isFinite, goal > 0, value.isFinite, value >= 0,
                  (value / goal).isFinite else { return nil }
            self.value = value
            self.goal = goal
        }

        var fraction: Double { value / goal }
        var displayFraction: Double { fraction < 1 ? min(fraction, 0.99) : fraction }
    }

    let day: Date
    let moveInMinutes: Bool
    let paused: Bool
    let move: Reading?
    let exercise: Reading?
    let stand: Reading?

    var readings: [Reading?] { [move, exercise, stand] }
    var complete: Bool { !paused && readings.allSatisfy { ($0?.fraction ?? 0) >= 1 } }
    var partial: Bool { readings.contains { $0 == nil } }
}

struct ActivityRingHistory: Sendable {
    static let cumulative = "activity.rings"
    static let streak = "activity.rings.streak"

    let calendar: Calendar
    let today: Date
    let days: [Date: ActivityRingDay]
    let firstDay: Date
    let completedExample: ActivityRingDay?
    let partialExample: ActivityRingDay?

    init(_ summaries: [ActivityRingDay], now: Date, calendar: Calendar) {
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
        var indexed: [Date: ActivityRingDay] = [:]
        var conflicts = Set<Date>()
        for summary in summaries where summary.day <= now {
            let date = calendar.startOfDay(for: summary.day)
            if let previous = indexed[date], previous != summary {
                conflicts.insert(date)
            }
            indexed[date] = summary
        }
        // A conflicting snapshot cannot establish an achievement.
        for date in conflicts { indexed[date] = nil }
        days = indexed
        firstDay = indexed.keys.min() ?? today
        completedExample = indexed.values.first { $0.complete }
        partialExample = indexed.values.first { $0.partial }
    }

    func evidence(for definitions: [BadgeUniverseDefinition]) -> [BadgeUniverseEvidence] {
        let completed = days.keys.filter { days[$0]?.complete == true }.sorted()
        let thresholds = Set(definitions.filter { $0.series == Self.cumulative }.map(\.threshold))
        let streakTargets = Set(definitions.filter { $0.series == Self.streak }.map(\.threshold))
        var points: [BadgeUniverseEvidence] = []
        var consecutive = 0
        var previous: Date?
        var peak: BadgeUniverseEvidence?
        for (index, date) in completed.enumerated() {
            let yesterday = calendar.date(byAdding: .day, value: -1, to: date)
            let adjacent = previous.flatMap { previous in
                yesterday.map { calendar.isDate(previous, inSameDayAs: $0) }
            } ?? false
            consecutive = adjacent ? consecutive + 1 : 1
            previous = date
            let id = "ring-\(date.timeIntervalSinceReferenceDate)"
            // Retain first crossings and the best observation of each series.
            let total = Double(index + 1)
            if index == completed.count - 1 || thresholds.contains(total) {
                points.append(.init(series: Self.cumulative, date: date, value: total, sourceID: id))
            }
            let streak = Double(consecutive)
            if streak > (peak?.value ?? 0) {
                let point = BadgeUniverseEvidence(series: Self.streak, date: date, value: streak, sourceID: id)
                peak = point
                if streakTargets.contains(streak) { points.append(point) }
            }
        }
        if let peak, !streakTargets.contains(peak.value) { points.append(peak) }
        return points
    }

    func month(containing date: Date) -> [Date] {
        guard let start = calendar.dateInterval(of: .month, for: date)?.start,
              let range = calendar.range(of: .day, in: .month, for: date) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
            .map { calendar.startOfDay(for: $0) }
    }
}

extension BadgeUniverseDefinition {
    var isActivityRing: Bool {
        series == ActivityRingHistory.cumulative || series == ActivityRingHistory.streak
    }
}
