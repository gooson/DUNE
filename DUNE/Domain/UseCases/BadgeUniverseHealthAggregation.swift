import Foundation

/// Deterministic aggregation of observed records. No current goal is projected into history.
enum BadgeUniverseHealthAggregation {
    struct ScoreObservation: Sendable {
        let date: Date
        let updatedAt: Date
        let scores: [String: Double]
        let sourceID: String
    }

    /// The first observed hour of a closed local date is the fixed daily observation.
    /// Missing components remain missing, even when a later hour has a higher score.
    static func scores(_ observations: [ScoreObservation], sleepFallback: [ScoreObservation] = [], now: Date, calendar: Calendar) -> [BadgeUniverseEvidence] {
        let today = calendar.startOfDay(for: now)
        let ordered = observations.filter { $0.date < today && $0.updatedAt <= now }.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
            return $0.sourceID < $1.sourceID
        }
        var indexByDay: [Date: Int] = [:]
        var daily: [ScoreObservation] = []
        for observation in ordered {
            let day = calendar.startOfDay(for: observation.date)
            guard indexByDay[day] == nil else { continue }
            indexByDay[day] = daily.count
            daily.append(observation)
        }
        for fallback in sleepFallback where fallback.date < today && fallback.updatedAt <= now {
            let day = calendar.startOfDay(for: fallback.date)
            if let index = indexByDay[day] {
                let existing = daily[index]
                if existing.scores["sleep"] == nil, let score = fallback.scores["sleep"] {
                    var values = existing.scores
                    values["sleep"] = score
                    daily[index] = .init(date: max(existing.date, fallback.date), updatedAt: existing.updatedAt,
                                        scores: values, sourceID: existing.sourceID + ":" + fallback.sourceID)
                }
            } else {
                indexByDay[day] = daily.count
                daily.append(fallback)
            }
        }
        daily.sort { $0.date < $1.date }
        var result: [BadgeUniverseEvidence] = []
        var validDates: [String: Set<Date>] = [:]
        for family in ["sleep", "condition", "readiness", "wellness"] {
            let points = daily.compactMap { observation -> BadgeUniverseEvidence? in
                guard let value = observation.scores[family], value.isFinite, (0...100).contains(value) else { return nil }
                // A synced historical row can be updated later; retain its original local record date.
                let measuredAt = calendar.isDate(observation.updatedAt, inSameDayAs: observation.date)
                    ? max(observation.date, observation.updatedAt) : observation.date
                return .init(series: "\(family).score", date: measuredAt, value: value, sourceID: observation.sourceID)
            }
            result += points
            result += countDays(points, series: "\(family).valid-days", calendar: calendar)
            result += countDays(points.filter { $0.value >= 80 }, series: "\(family).solid-days", calendar: calendar)
            result += countDays(points.filter { $0.value >= 90 }, series: "\(family).excellent-days", calendar: calendar)
            var previous: Date?
            var streak = 0
            for point in points {
                let day = calendar.startOfDay(for: point.date)
                streak = previous.flatMap { calendar.dateComponents([.day], from: $0, to: day).day } == 1 ? streak + 1 : 1
                result.append(.init(series: "\(family).check-streak", date: point.date, value: Double(streak), sourceID: point.sourceID))
                previous = day
            }
            for (window, minimum) in [(7, 6), (28, 23)] {
                var lower = 0
                var sum = 0.0
                for index in points.indices {
                    sum += points[index].value
                    let day = calendar.startOfDay(for: points[index].date)
                    guard let start = calendar.date(byAdding: .day, value: -(window - 1), to: day) else { continue }
                    while lower < index && points[lower].date < start { sum -= points[lower].value; lower += 1 }
                    let count = index - lower + 1
                    if count >= minimum {
                        result.append(.init(series: "\(family).avg\(window)", date: points[index].date,
                                            value: sum / Double(count), sourceID: points[index].sourceID))
                    }
                }
            }
            validDates[family] = Set(points.map { calendar.startOfDay(for: $0.date) })
            if family == "wellness" { result += countDays(points, series: "annual.wellness", calendar: calendar, annual: true) }
        }
        let allFour = daily.filter { observation in
            let day = calendar.startOfDay(for: observation.date)
            return ["sleep", "condition", "readiness", "wellness"].allSatisfy { validDates[$0]?.contains(day) == true }
        }.map { BadgeUniverseEvidence(series: "", date: $0.date, value: 1, sourceID: $0.sourceID) }
        result += countDays(allFour, series: "mix.four-pillars", calendar: calendar)
        return result
    }

    struct SleepObservation: Sendable {
        let day: Date
        let stages: [SleepStage]
        let isComplete: Bool
    }

    static func sleep(_ observations: [SleepObservation], now: Date, calendar: Calendar)
        -> (evidence: [BadgeUniverseEvidence], scores: [ScoreObservation]) {
        var evidence: [BadgeUniverseEvidence] = []
        var scores: [ScoreObservation] = []
        var stageDays: [BadgeUniverseEvidence] = []
        var efficientDays: [BadgeUniverseEvidence] = []
        var regularDays: [BadgeUniverseEvidence] = []
        var nights: [(day: Date, stages: [SleepStage])] = []
        var seen = Set<Date>()
        for observation in observations.sorted(by: { $0.day < $1.day }) {
            let day = calendar.startOfDay(for: observation.day)
            guard observation.isComplete, day < calendar.startOfDay(for: now),
                  let night = NightSleepTimeline.primary(stages: observation.stages),
                  night.end <= now, night.sleepDuration > 0, night.end.timeIntervalSince(night.start) <= 86_400,
                  seen.insert(day).inserted else { continue }
            let stages = night.segments.compactMap { segment -> SleepStage? in
                guard let stage = segment.stage else { return nil }
                return SleepStage(stage: stage, duration: segment.duration, startDate: segment.start,
                                  endDate: segment.end, sourceName: segment.sourceName)
            }
            let source = "sleep-primary:\(day.timeIntervalSince1970)"
            let point = BadgeUniverseEvidence(series: "", date: night.end, value: 1, sourceID: source)
            let kinds = Set(stages.map(\.stage))
            let hasStages = kinds.contains(.core) && kinds.contains(.deep) && kinds.contains(.rem)
            if hasStages { stageDays.append(point) }
            // Missing intervals are not measured wakefulness; do not turn them into
            // an inflated efficiency or synthesize a score from incomplete staging.
            guard night.gapDuration == 0 else { continue }
            nights.append((day, stages))
            let output = CalculateSleepScoreUseCase().execute(input: .init(stages: stages))
            if output.efficiency.isFinite, (0...100).contains(output.efficiency) {
                evidence.append(.init(series: "sleep.efficiency", date: night.end,
                                      value: output.efficiency, sourceID: source))
                if output.efficiency >= 90 { efficientDays.append(point) }
            }
            if hasStages && !kinds.contains(.unspecified) {
                scores.append(.init(date: night.end, updatedAt: night.end,
                                    scores: ["sleep": Double(output.score)], sourceID: source))
            }
            guard let start = calendar.date(byAdding: .day, value: -27, to: day) else { continue }
            nights.removeAll { $0.day < start }
            let window = nights.map(\.stages)
            if let regularity = CalculateSleepRegularityUseCase().execute(input: .init(sleepStagesByDay: window, calendar: calendar)),
               regularity.confidence == .high {
                evidence.append(.init(series: "sleep.regularity", date: night.end,
                                      value: Double(regularity.score), sourceID: source))
                if regularity.score >= 80 { regularDays.append(point) }
            }
        }
        evidence += countDays(stageDays, series: "sleep.stages-data", calendar: calendar)
        evidence += countDays(efficientDays, series: "sleep.efficiency-days", calendar: calendar)
        evidence += countDays(regularDays, series: "sleep.regularity-days", calendar: calendar)
        return (evidence, scores)
    }

    static func countDays(_ points: [BadgeUniverseEvidence], series: String, calendar: Calendar,
                          annual: Bool = false, weekly: Bool = false) -> [BadgeUniverseEvidence] {
        var seen = Set<Date>()
        var counts: [Int: Int] = [:]
        return points.sorted { $0.date == $1.date ? $0.sourceID < $1.sourceID : $0.date < $1.date }.compactMap { point in
            guard point.value.isFinite, point.value >= 0 else { return nil }
            let day = weekly ? calendar.dateInterval(of: .weekOfYear, for: point.date)?.start : calendar.startOfDay(for: point.date)
            guard let day, seen.insert(day).inserted else { return nil }
            let year = annual ? calendar.component(.year, from: point.date) : 0
            counts[year, default: 0] += 1
            return .init(series: series, date: point.date, value: Double(counts[year, default: 0]), sourceID: point.sourceID)
        }
    }

    static func coverage(_ points: [BadgeUniverseEvidence], series: String, calendar: Calendar) -> [BadgeUniverseEvidence] {
        let unique = countDays(points, series: series, calendar: calendar)
        var lower = 0
        return unique.indices.compactMap { index in
            let point = unique[index]
            guard let start = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: point.date)) else { return nil }
            while lower < index && unique[lower].date < start { lower += 1 }
            return .init(series: series, date: point.date, value: Double(index - lower + 1), sourceID: point.sourceID)
        }
    }

    static func coverageAll(_ domains: [[BadgeUniverseEvidence]], calendar: Calendar) -> [BadgeUniverseEvidence] {
        let uniqueDomains = domains.map { countDays($0, series: "", calendar: calendar) }
        let endpoints = Dictionary(grouping: domains.flatMap { $0 }) { calendar.startOfDay(for: $0.date) }
            .values.compactMap { $0.max { $0.date < $1.date } }.sorted { $0.date < $1.date }
        var lower = Array(repeating: 0, count: domains.count)
        var upper = lower
        return endpoints.compactMap { point in
            let day = calendar.startOfDay(for: point.date)
            guard let start = calendar.date(byAdding: .day, value: -27, to: day),
                  let end = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            var qualified = 0
            for index in uniqueDomains.indices {
                let points = uniqueDomains[index]
                while upper[index] < points.count && points[upper[index]].date < end { upper[index] += 1 }
                while lower[index] < upper[index] && points[lower[index]].date < start { lower[index] += 1 }
                if upper[index] - lower[index] >= 14 { qualified += 1 }
            }
            return .init(series: "wellness.coverage-all", date: point.date, value: Double(qualified), sourceID: point.sourceID)
        }
    }

    static func intake(_ ledger: IntakeLedger, now: Date, calendar: Calendar) -> [BadgeUniverseEvidence] {
        let valid = ledger.records.values.filter { !ledger.deleted.contains($0.id) && (try? $0.validate(now: now)) != nil }
        let groups = Dictionary(grouping: valid) { calendar.startOfDay(for: $0.consumedAt) }
        var water: [BadgeUniverseEvidence] = [], caffeine: [BadgeUniverseEvidence] = []
        var waterGoal: [BadgeUniverseEvidence] = [], caffeinePlan: [BadgeUniverseEvidence] = []
        for (day, records) in groups {
            let included = records.filter { $0.inclusion == .included }
            guard let date = included.map(\.consumedAt).max() else { continue }
            let summary = IntakeSummary(records: included)
            let point = BadgeUniverseEvidence(series: "", date: date, value: 1, sourceID: "intake:\(day.timeIntervalSince1970)")
            if summary.water != nil { water.append(point) }
            if summary.caffeine != nil { caffeine.append(point) }
            // Only closed dates; caffeine can still exceed its limit later today.
            guard day < calendar.startOfDay(for: now) else { continue }
            if let confirmed = ledger.confirmedWaterGoal(on: day, now: now, calendar: calendar), confirmed.value >= confirmed.goal {
                waterGoal.append(point)
            }
            if !records.contains(where: { $0.inclusion == .pending }),
               let amount = summary.caffeine, let limit = ledger.goals(on: day, calendar: calendar).caffeine,
               IntakeRecord.amountRange.contains(limit), amount <= limit { caffeinePlan.append(point) }
        }
        var result = countDays(water, series: "life.water-log", calendar: calendar)
        result += countDays(caffeine, series: "life.caffeine-log", calendar: calendar)
        result += countDays(waterGoal, series: "life.water-goal", calendar: calendar)
        result += countDays(caffeinePlan, series: "life.caffeine-plan", calendar: calendar)
        let weeks = Dictionary(grouping: waterGoal) { calendar.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        let qualified = weeks.values.compactMap { days -> BadgeUniverseEvidence? in
            let ordered = days.sorted { $0.date < $1.date }
            return ordered.count >= 5 ? ordered[4] : nil
        }
        result += countDays(qualified, series: "life.water-week", calendar: calendar, weekly: true)
        return result
    }

    /// Union overlapping sessions for cumulative minutes; never sum duplicate source intervals.
    static func mindfulness(_ intervals: [DateInterval], now: Date, calendar: Calendar) -> [BadgeUniverseEvidence] {
        let valid = intervals.filter { $0.start < $0.end && $0.end <= now && $0.duration.isFinite }
            .sorted { $0.start < $1.start }
        var result = valid.map { BadgeUniverseEvidence(series: "life.mindful-session", date: $0.end,
                                                       value: $0.duration / 60, sourceID: "mindful:\($0.start.timeIntervalSince1970)") }
        var merged: [DateInterval] = []
        for interval in valid {
            if let last = merged.last, interval.start < last.end {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else { merged.append(interval) }
        }
        var total = 0.0
        var days: [BadgeUniverseEvidence] = []
        for interval in merged {
            var cursor = interval.start
            while cursor < interval.end {
                guard let end = calendar.dateInterval(of: .day, for: cursor)?.end, end > cursor else { break }
                let stop = min(end, interval.end)
                total += stop.timeIntervalSince(cursor) / 60
                let stamp = stop.addingTimeInterval(-0.001)
                let source = "mindful:\(interval.start.timeIntervalSince1970)"
                days.append(.init(series: "", date: stamp, value: 1, sourceID: source))
                result.append(.init(series: "life.mindful-total", date: stamp, value: total, sourceID: source))
                cursor = stop
            }
        }
        result += countDays(days, series: "life.mindful-days", calendar: calendar)
        result += countDays(days, series: "annual.mindful", calendar: calendar, annual: true)
        return result
    }
}
