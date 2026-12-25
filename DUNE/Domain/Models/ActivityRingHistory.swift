import Foundation

struct ActivityRingDay: Sendable, Equatable {
    struct Reading: Sendable, Equatable {
        let value: Double
        let goal: Double

        init?(_ value: Double, _ goal: Double?) {
            guard let goal, goal.isFinite, goal > 0, value.isFinite, value >= 0 else { return nil }
            self.value = value
            self.goal = goal
        }

        var fraction: Double { value / goal }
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

    func evidence() -> [BadgeUniverseEvidence] {
        let completed = days.keys.filter { days[$0]?.complete == true }.sorted()
        var points: [BadgeUniverseEvidence] = []
        var consecutive = 0
        var previous: Date?
        for (index, date) in completed.enumerated() {
            let yesterday = calendar.date(byAdding: .day, value: -1, to: date)
            consecutive = previous == yesterday ? consecutive + 1 : 1
            previous = date
            let id = "ring-\(date.timeIntervalSinceReferenceDate)"
            points.append(.init(series: Self.cumulative, date: date, value: Double(index + 1), sourceID: id))
            points.append(.init(series: Self.streak, date: date, value: Double(consecutive), sourceID: id))
        }
        return points
    }

    func month(containing date: Date) -> [Date] {
        guard let start = calendar.dateInterval(of: .month, for: date)?.start,
              let range = calendar.range(of: .day, in: .month, for: date) else { return [] }
        return range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: start) }
    }
}

extension BadgeUniverseDefinition {
    var isActivityRing: Bool {
        series == ActivityRingHistory.cumulative || series == ActivityRingHistory.streak
    }
}
