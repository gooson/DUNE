import Foundation

/// The data that can leave DUNE in a poster. A snapshot owns no source records.
struct HeroShareSnapshot: Equatable, Sendable {
    enum Metric: String, Sendable {
        case energy, condition, insight, timeline, recovery, readiness, workoutLoad, wellness, tonightSleep, bodyAge, habits

        var title: LocalizedStringResource {
            switch self {
            case .energy: "Energy Balance"
            case .condition: "Condition"
            case .insight: "Today's Insight"
            case .timeline: "Day Timeline"
            case .recovery: "Recovery & Sleep"
            case .readiness: "Training Readiness"
            case .workoutLoad: "Today's Workout Load"
            case .wellness: "Wellness"
            case .tonightSleep: "Tonight's Sleep"
            case .bodyAge: "Body Age"
            case .habits: "Today's Habits"
            }
        }

        var preset: WavePreset {
            switch self {
            case .energy, .condition, .insight, .timeline, .recovery: .today
            case .readiness, .workoutLoad: .train
            case .wellness, .tonightSleep, .bodyAge: .wellness
            case .habits: .life
            }
        }
    }

    struct Fact: Equatable, Sendable {
        let title: String
        let value: String
        var symbol: String? = nil
    }

    /// Only generic event categories and optionally recorded times enter a poster.
    struct TimelineEvent: Equatable, Sendable {
        let title: String
        let symbol: String
        let time: Date?
        var isPlanned = false
        var status: String? = nil
        /// Frozen display metadata. The poster must require separate opt-ins before rendering these.
        var privateName: String? = nil
        var source: String? = nil
        var durationSeconds: Double? = nil
        var end: Date? = nil
    }

    struct ComponentScore: Equatable, Sendable {
        let component: Component
        let score: Int
    }

    struct Point: Equatable, Sendable {
        let position: Double
        let value: Int
        let segment: Int
    }

    enum Component: String, Sendable {
        case hrv, restingHeartRate, sleep, muscleFatigue, trend, condition, body, posture

        var title: LocalizedStringResource {
            switch self {
            case .hrv: "HRV"
            case .restingHeartRate: "Resting Heart Rate"
            case .sleep: "Sleep"
            case .muscleFatigue: "Muscle Fatigue"
            case .trend: "Trend"
            case .condition: "Condition"
            case .body: "Body"
            case .posture: "Posture"
            }
        }

        var symbol: String {
            switch self {
            case .hrv: "waveform.path.ecg"
            case .restingHeartRate: "heart"
            case .sleep: "moon"
            case .muscleFatigue: "figure.strengthtraining.traditional"
            case .trend: "chart.xyaxis.line"
            case .condition: "bolt.heart"
            case .body: "figure.stand"
            case .posture: "figure.mind.and.body"
            }
        }
    }

    enum Evidence: Equatable, Sendable {
        case trend([Point]), components([Component]), habits, none
        case facts([Fact]), timeline([TimelineEvent]), bars([Int?])
        case range(lower: Double, upper: Double, maximum: Double, value: Double)
        case meter(value: Int)
    }

    let metric: Metric
    let value: Int
    let total: Int?
    let date: Date
    let evidence: Evidence
    var isExample = false
    var isCalibrating = false
    var displayValue: String? = nil
    var unit: String? = nil
    var status: String? = nil
    var footerNote: String? = nil
    var isPartial = false
    var insightFacts: [Fact] = []
    /// Actual workouts in the activity insight, in source display order. No record objects leave this boundary.
    var insightWorkouts: [TimelineEvent] = []
    var insightWorkoutCount: Int? = nil
    var insightLandscapeAsset: String? = nil
    var privateName: String? = nil
    var source: String? = nil
    var componentScores: [ComponentScore] = []
    var recoveryDebtMinutes: Double? = nil
    var bodyAgeCoverageCount: Int? = nil
    /// A real, frozen time anchor for timeline clocks; nil when no recorded time exists.
    var referenceTime: Date? = nil

    var hasEventTimes: Bool {
        if metric == .insight, referenceTime != nil { return true }
        if insightWorkouts.contains(where: { $0.time != nil || $0.end != nil }) { return true }
        guard case .timeline(let events) = evidence else { return false }
        return events.contains { $0.time != nil }
    }

    var hasPrivateNames: Bool {
        if privateName != nil { return true }
        if insightWorkouts.contains(where: { $0.privateName != nil }) { return true }
        guard case .timeline(let events) = evidence else { return false }
        return events.contains { $0.privateName != nil }
    }

    var hasSources: Bool {
        if source != nil { return true }
        if insightWorkouts.contains(where: { $0.source != nil }) { return true }
        guard case .timeline(let events) = evidence else { return false }
        return events.contains { $0.source != nil }
    }

    static func energy(_ estimate: TodayEnergyEstimate, day: Date, isExample: Bool = false) -> Self? {
        guard let first = estimate.points.first, let last = estimate.latest else { return nil }
        let duration = last.date.timeIntervalSince(first.date)
        let points = estimate.points.map { point in
            Point(position: duration > 0 ? point.date.timeIntervalSince(first.date) / duration : 1,
                  value: point.percent, segment: point.segment)
        }
        return Self(metric: .energy, value: last.percent, total: nil, date: day,
                    evidence: points.count > 1 ? .trend(points) : .none, isExample: isExample)
    }

    static func condition(_ score: ConditionScore, recent: [ConditionScore] = [], calendar: Calendar = .current) -> Self {
        let day = calendar.startOfDay(for: score.date)
        let start = calendar.date(byAdding: .day, value: -6, to: day) ?? day
        var scoresByDay = [Date: ConditionScore]()
        for candidate in recent where candidate.date < score.date {
            let candidateDay = calendar.startOfDay(for: candidate.date)
            guard candidateDay >= start, candidateDay < day else { continue }
            if scoresByDay[candidateDay].map({ $0.date < candidate.date }) ?? true {
                scoresByDay[candidateDay] = candidate
            }
        }
        scoresByDay[day] = score
        var segment = 0
        var previousOffset: Int?
        let points = scoresByDay.keys.sorted().compactMap { observationDay -> Point? in
            guard let observation = scoresByDay[observationDay],
                  let offset = calendar.dateComponents([.day], from: start, to: observationDay).day else { return nil }
            if let previousOffset, offset != previousOffset + 1 { segment += 1 }
            previousOffset = offset
            return Point(position: Double(offset) / 6, value: observation.score, segment: segment)
        }
        return Self(metric: .condition, value: score.score, total: 100, date: score.date,
                    evidence: points.count > 1 ? .trend(points) : .none)
    }

    static func readiness(_ readiness: TrainingReadiness, sleepAvailable: Bool, recoveryAvailable: Bool) -> Self {
        var components: [Component] = []
        if !readiness.isCalibrating, readiness.measurementDates != nil { components = [.hrv, .restingHeartRate] }
        if sleepAvailable { components.append(.sleep) }
        if recoveryAvailable { components.append(.muscleFatigue) }
        if readiness.components.trendBonus != 0 { components.append(.trend) }
        var snapshot = Self(metric: .readiness, value: readiness.score, total: 100, date: readiness.evaluationDate,
                    evidence: components.isEmpty ? .none : .components(components),
                    isCalibrating: readiness.isCalibrating)
        if !readiness.isCalibrating {
            snapshot.componentScores = components.compactMap { component in
                let score: Int
                switch component {
                case .hrv: score = readiness.components.hrvScore
                case .restingHeartRate: score = readiness.components.rhrScore
                case .sleep: score = readiness.components.sleepScore
                case .muscleFatigue: score = readiness.components.fatigueScore
                case .trend: score = readiness.components.trendBonus
                default: return nil
                }
                return ComponentScore(component: component, score: score)
            }
        }
        return snapshot
    }

    static func wellness(_ score: WellnessScore) -> Self {
        let components: [Component] = [
            score.sleepScore.map { _ in .sleep },
            score.conditionScore.map { _ in .condition },
            score.bodyScore.map { _ in .body },
            score.postureScore.map { _ in .posture },
        ].compactMap { $0 }
        var snapshot = Self(metric: .wellness, value: score.score, total: 100, date: score.evaluationDate,
                    evidence: components.isEmpty ? .none : .components(components))
        snapshot.componentScores = [
            score.sleepScore.map { ComponentScore(component: .sleep, score: $0) },
            score.conditionScore.map { ComponentScore(component: .condition, score: $0) },
            score.bodyScore.map { ComponentScore(component: .body, score: $0) },
            score.postureScore.map { ComponentScore(component: .posture, score: $0) },
        ].compactMap { $0 }
        return snapshot
    }

    static func habits(completed: Int, total: Int, day: Date) -> Self? {
        guard total > 0 else { return nil }
        return Self(metric: .habits, value: min(max(0, completed), total), total: total, date: day, evidence: .habits)
    }
}

enum HeroShareFormat: String, CaseIterable, Sendable {
    case feed, story

    var size: CGSize { CGSize(width: 360, height: self == .feed ? 450 : 640) }

    var label: LocalizedStringResource {
        switch self {
        case .feed: "Feed 4:5"
        case .story: "Story 9:16"
        }
    }
}
