import Foundation

struct WellnessRecordCoverage: Sendable {
    enum Metric: String, CaseIterable, Sendable {
        case sleep, rhr, steps, vo2max
    }

    struct Reading: Sendable {
        let day: Date
        let measuredAt: Date
        let value: Double
        let sources: [String]
        var vitalDay: VitalSourceDay? = nil
    }

    struct Window: Sendable {
        static let dayCount = 28

        let end: Date
        let days: [Date]
        let calendar: Calendar

        var start: Date { days.first ?? end }
        var lastDay: Date { days.last ?? end }

        init(now: Date, calendar: Calendar = .current) {
            self.calendar = calendar
            let end = calendar.startOfDay(for: now)
            self.end = end
            days = (-Self.dayCount ..< 0).compactMap { calendar.date(byAdding: .day, value: $0, to: end) }
        }

        func includes(_ date: Date) -> Bool { date >= start && date < end }

        func firstCompleteDay(from boundary: Date?) -> Date {
            guard let boundary, boundary > start else { return start }
            let day = calendar.startOfDay(for: boundary)
            return boundary == day ? day : (calendar.date(byAdding: .day, value: 1, to: day) ?? end)
        }
    }

    enum History: Sendable {
        case records([Date: Reading])
        case unavailable

        init(readings: [Reading], window: Window) {
            var days: [Date: Reading] = [:]
            for reading in readings where reading.value.isFinite && reading.value >= 0 {
                let day = window.calendar.startOfDay(for: reading.day)
                guard window.includes(day), window.includes(reading.measuredAt) else { continue }
                if let existing = days[day], existing.measuredAt >= reading.measuredAt { continue }
                days[day] = Reading(day: day, measuredAt: reading.measuredAt, value: reading.value,
                                    sources: reading.sources, vitalDay: reading.vitalDay)
            }
            self = .records(days)
        }

        var isUnavailable: Bool {
            if case .unavailable = self { return true }
            return false
        }

        var readings: [Reading] {
            guard case .records(let days) = self else { return [] }
            return days.sorted { $0.key > $1.key }.map(\.value)
        }

        func hasReading(on day: Date) -> Bool {
            reading(on: day) != nil
        }

        func reading(on day: Date) -> Reading? {
            guard case .records(let days) = self else { return nil }
            return days[day]
        }
    }

    enum DayStatus: CaseIterable, Hashable {
        case recorded, recordedInPartialDay, empty, outsideHistory, partialDay, unavailable
    }

    let window: Window
    let histories: [Metric: History]
    let limitedStarts: [Metric: Date]
    let checkedAt: Date?
    private let incompleteSleepDays: Set<Date>

    init(
        window: Window, histories: [Metric: History], limitedStarts: [Metric: Date] = [:],
        checkedAt: Date? = nil, incompleteSleepDays: Set<Date> = []
    ) {
        self.window = window
        self.limitedStarts = limitedStarts
        self.checkedAt = checkedAt
        var filtered = histories
        var incompleteSleepDays = incompleteSleepDays
        for (metric, boundary) in limitedStarts {
            guard let history = histories[metric], !history.isUnavailable else { continue }
            let readable: [Reading] = history.readings.compactMap { reading in
                guard reading.measuredAt >= boundary else { return nil }
                switch metric {
                case .steps: return reading.day >= window.firstCompleteDay(from: boundary) ? reading : nil
                case .sleep:
                    // A session clipped at the authorization boundary cannot represent a complete night.
                    guard !incompleteSleepDays.contains(reading.day),
                          reading.day > window.calendar.startOfDay(for: boundary),
                          let vitalDay = reading.vitalDay, !vitalDay.adopted.isEmpty,
                          vitalDay.adopted.allSatisfy({ $0.start > boundary }) else {
                        incompleteSleepDays.insert(reading.day)
                        return nil
                    }
                    var sanitized = reading
                    sanitized.vitalDay = .init(day: vitalDay.day, value: vitalDay.value, measuredAt: vitalDay.measuredAt,
                                               adopted: vitalDay.adopted, overlaps: vitalDay.overlaps.filter { $0.start >= boundary })
                    return sanitized
                case .rhr, .vo2max:
                    guard reading.day >= window.calendar.startOfDay(for: boundary) else { return nil }
                    guard let vitalDay = reading.vitalDay else { return reading }
                    guard vitalDay.adopted.allSatisfy({ $0.start >= boundary }) else { return nil }
                    var sanitized = reading
                    sanitized.vitalDay = .init(day: vitalDay.day, value: vitalDay.value, measuredAt: vitalDay.measuredAt,
                                               adopted: vitalDay.adopted, overlaps: vitalDay.overlaps.filter { $0.start >= boundary })
                    return sanitized
                }
            }
            filtered[metric] = .init(readings: readable, window: window)
        }
        self.histories = filtered
        self.incompleteSleepDays = incompleteSleepDays
    }

    subscript(metric: Metric) -> History { histories[metric] ?? .unavailable }

    func dayStatus(for metric: Metric, on day: Date) -> DayStatus {
        guard !self[metric].isUnavailable else { return .unavailable }
        if let boundary = limitedStarts[metric] {
            let boundaryDay = window.calendar.startOfDay(for: boundary)
            if day < boundaryDay { return .outsideHistory }
            if day == boundaryDay, boundary > day || metric == .sleep {
                return self[metric].hasReading(on: day) ? .recordedInPartialDay : .partialDay
            }
        }
        if metric == .sleep, incompleteSleepDays.contains(day) { return .partialDay }
        return self[metric].hasReading(on: day) ? .recorded : .empty
    }
}

struct WellnessBodyAgeExperiment: Sendable {
    static let dayCount = 14
    static let ageRange = 18...120

    // Only summaries travel with an enabled health mirror. No birthday or raw heart-rate samples.
    struct Supplement: Codable, Equatable, Sendable {
        let age: Int?
        let activity: [Activity]
        let peakVO2: Double?
    }

    struct Activity: Codable, Equatable, Sendable {
        let date: Date
        let steps: Double?
        let watchHours: Int
        let zoneMinutes: Int?
        var runMinutes: Int? = nil
        var stairMinutes: Int? = nil
        var strengthMinutes: Int? = nil
        var fallbackMinutes: Int? = nil
        // Local evidence for this calculation. Older and mirrored summaries omit it.
        var measuredZoneMinutes: Int? = nil

        private enum CodingKeys: String, CodingKey {
            case date, steps, watchHours, zoneMinutes, runMinutes, stairMinutes, strengthMinutes, fallbackMinutes
        }
    }

    struct Day: Sendable, Identifiable {
        var id: Date { date }
        let date: Date
        let restingBPM: Double?
        let sleepMinutes: Double?
        let activity: Activity?

        var hasCoverage: Bool { (10...25).contains(activity?.watchHours ?? 0) }
        // Context only. Walking can contribute to heart-rate zones and must not be counted twice.
        var steps: Double? {
            guard hasCoverage, let value = activity?.steps, (1...200_000).contains(value) else { return nil }
            return value
        }
        var zoneMinutes: Double? {
            let hasCardio = (activity?.runMinutes ?? 0) > 0 || (activity?.stairMinutes ?? 0) > 0
            guard hasCardio || (hasCoverage && restingBPM != nil), let value = activity?.zoneMinutes,
                  (0...3_000).contains(value) else { return nil }
            return Double(value)
        }

        var strengthMinutes: Double? {
            guard let value = activity?.strengthMinutes, (1...1_500).contains(value) else { return nil }
            return Double(value)
        }

        init(date: Date, restingBPM: Double?, sleepMinutes: Double?, activity: Activity? = nil) {
            self.date = date
            // Conservative input validity limits for the beta. Avoid counting nap-only records as nights.
            self.restingBPM = restingBPM.flatMap { (30...120).contains($0) ? $0 : nil }
            self.sleepMinutes = sleepMinutes.flatMap { (180...840).contains($0) ? $0 : nil }
            self.activity = activity?.date == date ? activity : nil
        }
    }

    struct Workout: Sendable {
        enum Kind: Int, Sendable { case run, fastRun, stairs, strength }
        let kind: Kind
        let start: Date
        let duration: TimeInterval
        var pauses: [DateInterval] = []
        var end: Date? = nil

        // Keep a single activity per clock minute across overlapping apps and midnight.
        func merge(into days: inout [Date: WatchDay], window: DateInterval, calendar: Calendar) {
            guard (60...86_400).contains(duration), start < window.end,
                  start >= window.start.addingTimeInterval(-86_400) else { return }
            var remaining = Int(duration / 60)
            var date = start
            let end = min(window.end, self.end ?? start.addingTimeInterval(86_400))
            while remaining > 0 && date.addingTimeInterval(60) <= end {
                if let pause = pauses.first(where: { $0.start < date.addingTimeInterval(60) && $0.end > date }) {
                    date = pause.end
                    continue
                }
                if date >= window.start {
                    let day = calendar.startOfDay(for: date)
                    days[day, default: .init()].record(kind: kind, at: date)
                }
                date = date.addingTimeInterval(60)
                remaining -= 1
            }
        }
    }

    struct WatchDay: Sendable {
        private var training = [Int: Workout.Kind]()

        mutating func record(kind: Workout.Kind, at date: Date) {
            let minute = Int(floor(date.timeIntervalSinceReferenceDate / 60))
            if let previous = training[minute], previous.rawValue >= kind.rawValue { return }
            training[minute] = kind
        }

        private var hours = Set<Date>()
        private var minutes = [Int: (sum: Double, count: Int)]()
        var hourCount: Int { hours.count }

        mutating func record(bpm: Double, at date: Date, calendar: Calendar) {
            guard (20...300).contains(bpm), let hour = calendar.dateInterval(of: .hour, for: date)?.start else { return }
            hours.insert(hour)
            let minute = Int(floor(date.timeIntervalSinceReferenceDate / 60))
            var bucket = minutes[minute] ?? (0, 0)
            bucket.sum += bpm
            bucket.count += 1
            minutes[minute] = bucket
        }

        // Prefer measured reserve zones. When pulse is missing only a recorded workout can fill a gap.
        func activity(date: Date, age: Int?, restingBPM: Double?, steps: Double?) -> Activity {
            let run = training.values.filter { $0 == .run || $0 == .fastRun }.count
            let stairs = training.values.filter { $0 == .stairs }.count
            let strength = training.values.filter { $0 == .strength }.count
            var zones = 0
            var measuredZones = 0
            var fallback = 0
            var measured = false
            for minute in Set(minutes.keys).union(training.keys) {
                let kind = training[minute]
                if kind == .strength { continue }
                guard kind != nil || hourCount >= 10 else { continue }
                if let bucket = minutes[minute], let age, let restingBPM,
                   ageRange.contains(age), 220 - Double(age) > restingBPM {
                    measured = true
                    let reserve = 220 - Double(age) - restingBPM
                    let bpm = bucket.sum / Double(bucket.count)
                    if bpm >= restingBPM + 0.6 * reserve { measuredZones += 2 }
                    else if bpm >= restingBPM + 0.4 * reserve { measuredZones += 1 }
                } else if let kind {
                    zones += kind == .fastRun ? 2 : 1
                    fallback += 1
                }
            }
            return Activity(date: date, steps: steps, watchHours: hourCount,
                            zoneMinutes: measured || fallback > 0 ? measuredZones + zones : nil,
                            runMinutes: run, stairMinutes: stairs, strengthMinutes: strength,
                            fallbackMinutes: fallback, measuredZoneMinutes: measured ? measuredZones : nil)
        }
    }

    enum Metric: CaseIterable, Sendable {
        case restingHeartRate, sleep, zones, strength

        // Wearable terms of Esmaeilpour et al., doi:10.1038/s41746-026-03433-4, eqs 8–9.
        // Unit weights in this beta, without the study cohort's covariance adjustment.
        func years(for value: Double) -> Double {
            switch self {
            case .restingHeartRate:
                return max(0, min(value, 80) - 60) / 10 * log(1.08) / 0.1
                    + max(0, value - 80) / 10 * log(1.33) / 0.1
            case .sleep:
                let hours = value / 60
                return (max(0, 6 - hours) * log(1.20) + max(0, hours - 9) * log(1.34)) / 0.1
            case .strength:
                // DUNE interpolates to the aerobic-adjusted HR for 90–119 min/week, PMID 42230125.
                return min(1, max(0, value) / 90) * log(0.87) / 0.1
            case .zones:
                let knots: [(Double, Double)] = [(115, 1), (245, 0.76), (418, 0.71), (500, 0.68)]
                for (a, b) in zip(knots, knots.dropFirst()) where value < b.0 {
                    let fraction = max(0, (value - a.0) / (b.0 - a.0))
                    return (log(a.1) + fraction * (log(b.1) - log(a.1))) / 0.1
                }
                return log(0.68) / 0.1
            }
        }
    }

    struct Factor: Sendable, Identifiable {
        let id: Metric
        let count: Int
        let value: Double
        var years: Double { id.years(for: value) }
    }

    struct ReadEvidence: Sendable {
        var failed = false
        var limitedStart: Date?
        var workoutLimitedStart: Date?
    }

    let chronologicalAge: Int?
    let days: [Day]
    let peakVO2: Double?
    let factors: [Factor]
    let estimate: Int?
    let window: DateInterval?
    let reads: [Metric: ReadEvidence]
    let historyCheckFailed: Bool

    func usedFactor(_ metric: Metric) -> Factor? {
        guard estimate != nil else { return nil }
        return factors.first { $0.id == metric }
    }

    var hasFailedReads: Bool { reads.values.contains(where: \.failed) }

    var measuredZoneMinutes: Int? {
        let values = days.filter { $0.zoneMinutes != nil }.compactMap { $0.activity?.measuredZoneMinutes }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    var fallbackMinutes: Int {
        days.filter { $0.zoneMinutes != nil }.compactMap { $0.activity?.fallbackMinutes }.reduce(0, +)
    }
    var isPartial: Bool {
        [.restingHeartRate, .sleep, .zones].contains { metric in
            !factors.contains { $0.id == metric && $0.count == Self.dayCount }
        } || days.contains { ($0.activity?.fallbackMinutes ?? 0) > 0 }
    }

    init(
        chronologicalAge: Int?, days: [Day], peakVO2: Double? = nil,
        window: DateInterval? = nil, reads: [Metric: ReadEvidence] = [:], historyCheckFailed: Bool = false
    ) {
        self.chronologicalAge = chronologicalAge
        self.days = days
        self.peakVO2 = peakVO2.flatMap { (10...90).contains($0) ? $0 : nil }
        self.window = window
        self.reads = reads
        self.historyCheckFailed = historyCheckFailed
        guard days.count <= Self.dayCount, Set(days.map(\.date)).count == days.count else {
            factors = []
            estimate = nil
            return
        }
        func factor(_ metric: Metric, _ values: [Double], weekly: Bool = false) -> Factor? {
            guard !values.isEmpty else { return nil }
            // Observed training over two weeks. Never extrapolate one training day to seven.
            let divisor = weekly ? 2.0 : Double(values.count)
            return Factor(id: metric, count: values.count, value: values.reduce(0, +) / divisor)
        }
        let physiology = [
            factor(.restingHeartRate, days.compactMap(\.restingBPM)),
            factor(.sleep, days.compactMap(\.sleepMinutes))
        ].compactMap { $0 }
        // Activity alone never produces an age. Exclude steps because we cannot adjust for overlap with zones.
        factors = physiology + [
            factor(.zones, days.compactMap(\.zoneMinutes), weekly: true),
            factor(.strength, days.compactMap(\.strengthMinutes), weekly: true)
        ].compactMap { $0 }
        guard let age = chronologicalAge, Self.ageRange.contains(age), !physiology.isEmpty else {
            estimate = nil
            return
        }
        let adjusted = Double(age) + factors.reduce(0) { $0 + $1.years }
        estimate = Int(max(18, adjusted).rounded())
    }

    func applyingAge(_ age: Int) -> Self {
        .init(chronologicalAge: age, days: days, peakVO2: peakVO2, window: window, reads: reads,
              historyCheckFailed: historyCheckFailed)
    }

    static func age(from birth: DateComponents, on date: Date, timeZone: TimeZone) -> Int? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let year = birth.year, let month = birth.month, let day = birth.day, year > 0,
              let birthday = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              birthday <= date,
              calendar.component(.year, from: birthday) == year,
              calendar.component(.month, from: birthday) == month,
              calendar.component(.day, from: birthday) == day
        else { return nil }
        return calendar.dateComponents([.year], from: birthday, to: date).year
    }
}

struct WellnessBodyAgeResearchAccess: Sendable {
    let load: @Sendable () async -> WellnessBodyAgeExperiment
    let requestBirthDateAccess: (@Sendable () async throws -> Void)?
    var loadAfterPermissionChange: (@Sendable () async -> WellnessBodyAgeExperiment)? = nil
}
