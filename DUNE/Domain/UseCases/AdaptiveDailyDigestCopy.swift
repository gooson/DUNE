import Foundation

struct AdaptiveDailyDigestCopy: Equatable, Sendable {
    struct Facts: Sendable {
        let date: Date
        let steps: Int?
        let sleepMinutes: Double?
        let workoutMinutes: Int?
        let workoutCount: Int?
        let conditionScore: Int?
        let conditionDelta: Int?

        init(date: Date, steps: Int? = nil, sleepMinutes: Double? = nil,
             workoutMinutes: Int? = nil, workoutCount: Int? = nil,
             conditionScore: Int? = nil, conditionDelta: Int? = nil) {
            self.date = date
            self.steps = steps
            self.sleepMinutes = sleepMinutes
            self.workoutMinutes = workoutMinutes
            self.workoutCount = workoutCount
            self.conditionScore = conditionScore
            self.conditionDelta = conditionDelta
        }
    }

    let title: String
    let body: String
    var metric: NotificationPreviewMetric? = nil

    static func make(for date: Date, facts: Facts?, calendar: Calendar = .current) -> Self {
        let fallback = generic(for: date, calendar: calendar)
        guard let facts, calendar.isDate(facts.date, inSameDayAs: date) else { return fallback }
        var records: [Self] = []
        if let score = facts.conditionScore, (0...100).contains(score) {
            let scoreText = score.formatted()
            let body: String
            let title: String
            if let delta = facts.conditionDelta, (-100...100).contains(delta), delta > 0 {
                title = AdaptiveNotificationCopy.choose(String(localized: "A step up from yesterday"),
                    alternatives: [String(localized: "Your condition improved today")], on: date, calendar: calendar)
                body = String(localized: "Condition \(scoreText). Up \(delta) points from yesterday.")
            } else if let delta = facts.conditionDelta, (-100...100).contains(delta), delta < 0 {
                title = AdaptiveNotificationCopy.choose(String(localized: "Today's condition recap"),
                    alternatives: [String(localized: "Checking in with your condition")], on: date, calendar: calendar)
                body = String(localized: "Condition \(scoreText). Down \(abs(delta)) points from yesterday.")
            } else {
                title = AdaptiveNotificationCopy.choose(String(localized: "Today's condition recap"),
                    alternatives: [String(localized: "Checking in with your condition")], on: date, calendar: calendar)
                body = String(localized: "Condition score: \(scoreText).")
            }
            records.append(.init(title: title, body: body, metric: .init(value: scoreText, label: String(localized: "Condition"))))
        }
        if let steps = facts.steps, (1...200_000).contains(steps) {
            let count = steps.formatted()
            let title = steps >= 10_000
                ? AdaptiveNotificationCopy.choose(String(localized: "A \(count)-step day"), alternatives: [String(localized: "Ten thousand steps and counting")], on: date, calendar: calendar)
                : AdaptiveNotificationCopy.choose(String(localized: "Today's footsteps"), alternatives: [String(localized: "Every step adds up"), String(localized: "Your day in steps")], on: date, calendar: calendar)
            let body = steps >= 10_000
                ? String(localized: "You reached your daily step goal with \(count) steps.")
                : String(localized: "You recorded \(count) steps today.")
            records.append(.init(title: title, body: body, metric: .init(value: count, label: String(localized: "Steps"))))
        }
        if let minutes = facts.workoutMinutes, (1...1_440).contains(minutes),
           let count = facts.workoutCount, (1...1_000).contains(count) {
            records.append(.init(title: AdaptiveNotificationCopy.choose(String(localized: "Today's workout chapter"), alternatives: [String(localized: "A day of movement"), String(localized: "Today in training")], on: date, calendar: calendar),
                                 body: String(localized: "\(count) workouts · \(minutes) minutes of activity today."),
                                 metric: .init(value: minutes.formatted(), label: String(localized: "Workout Minutes"))))
        }
        if let minutes = facts.sleepMinutes, minutes.isFinite, (1...1_440).contains(minutes) {
            let duration = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
            records.append(.init(title: AdaptiveNotificationCopy.choose(String(localized: "Last night's chapter"), alternatives: [String(localized: "A look back at last night"), String(localized: "Today's sleep recap")], on: date, calendar: calendar),
                                 body: String(localized: "Last night you recorded \(duration) of sleep."),
                                 metric: .init(value: duration, label: String(localized: "Sleep"))))
        }
        guard let first = records.first else { return fallback }
        let selected = AdaptiveNotificationCopy.choose(first, alternatives: Array(records.dropFirst()), on: date, calendar: calendar)
        let capturedTime = facts.date.formatted(date: .omitted, time: .shortened)
        let timing = String(localized: "As of \(capturedTime).")
        return .init(title: selected.title, body: "\(selected.body) \(timing)", metric: selected.metric)
    }

    static func generic(for date: Date, calendar: Calendar = .current) -> Self {
        let copies = [
            Self(title: String(localized: "How did today go?"), body: String(localized: "Take a moment to look back at today's health records.")),
            Self(title: String(localized: "Today's footprints"), body: String(localized: "See the activity you recorded today.")),
            Self(title: String(localized: "A page from today"), body: String(localized: "Review the health records from your day.")),
            Self(title: String(localized: "The day in review"), body: String(localized: "Look back on your movement and sleep records.")),
            Self(title: String(localized: "Your evening recap"), body: String(localized: "See today's recorded health metrics.")),
            Self(title: String(localized: "Today's little moments"), body: String(localized: "Reflect on the records you made today.")),
            Self(title: String(localized: "Close the chapter on today"), body: String(localized: "Review your day before tomorrow begins.")),
            Self(title: String(localized: "Tonight’s record book"), body: String(localized: "Take a quiet moment to see the day’s records."))
        ]
        let copy = AdaptiveNotificationCopy.choose(copies[0], alternatives: Array(copies.dropFirst()), on: date, calendar: calendar)
        return .init(title: "📖 \(copy.title)", body: copy.body)
    }
}
