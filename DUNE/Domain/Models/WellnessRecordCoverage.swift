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
                days[day] = reading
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
            guard case .records(let days) = self else { return false }
            return days[day] != nil
        }
    }

    let window: Window
    let histories: [Metric: History]

    subscript(metric: Metric) -> History { histories[metric] ?? .unavailable }
}

struct WellnessBodyAgeExperiment: Sendable {
    static let dayCount = 7

    struct Day: Sendable, Identifiable {
        var id: Date { date }
        let date: Date
        let steps: Double?
        let watchHeartRateHours: Int?

        var usableSteps: Double? {
            guard let steps, (1...200_000).contains(steps) else { return nil }
            return steps
        }
    }

    struct Model: Sendable {
        static let ageRange = 20...84
        let intercept: Double
        let ageWeight: Double
        let stepMaxWeight: Double
        let stepSDWeight: Double
        let minimumWatchHours: Int

        init?(configuration: String) {
            let fields = configuration.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count == 5,
                  let intercept = Double(fields[0]), intercept.isFinite,
                  let ageWeight = Double(fields[1]), ageWeight.isFinite,
                  let stepMaxWeight = Double(fields[2]), stepMaxWeight.isFinite,
                  let stepSDWeight = Double(fields[3]), stepSDWeight.isFinite,
                  let minimumWatchHours = Int(fields[4]), (1...24).contains(minimumWatchHours)
            else { return nil }
            self.intercept = intercept
            self.ageWeight = ageWeight
            self.stepMaxWeight = stepMaxWeight
            self.stepSDWeight = stepSDWeight
            self.minimumWatchHours = minimumWatchHours
        }

        func estimate(age: Int, days: [Day]) -> Int? {
            guard Self.ageRange.contains(age), days.count == WellnessBodyAgeExperiment.dayCount,
                  Set(days.map(\.date)).count == days.count,
                  days.allSatisfy({ ($0.watchHeartRateHours ?? 0) >= minimumWatchHours })
            else { return nil }
            let counts = days.compactMap(\.usableSteps)
            guard counts.count == days.count, let maximum = counts.max() else { return nil }
            let mean = counts.reduce(0, +) / Double(counts.count)
            let variance = counts.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(counts.count - 1)
            let value = (intercept + ageWeight * Double(age) + stepMaxWeight * maximum
                         + stepSDWeight * variance.squareRoot()).rounded()
            guard value.isFinite, value > 0, value < 150 else { return nil }
            return Int(value)
        }
    }

    let chronologicalAge: Int?
    let days: [Day]
    let estimate: Int?
    let minimumWatchHours: Int?
    let inputReadFailed: Bool
    let stepReadFailed: Bool

    init(
        chronologicalAge: Int?,
        days: [Day],
        model: Model? = nil,
        stepReadFailed: Bool = false,
        watchReadFailed: Bool = false
    ) {
        self.chronologicalAge = chronologicalAge
        self.days = days
        self.minimumWatchHours = model?.minimumWatchHours
        self.stepReadFailed = stepReadFailed
        self.inputReadFailed = stepReadFailed || (model != nil && watchReadFailed)
        if inputReadFailed {
            estimate = nil
        } else if let model {
            estimate = chronologicalAge.flatMap { model.estimate(age: $0, days: days) }
        } else {
            estimate = Self.stepReferenceAge(days: days)
        }
    }

    // Pooled daily step means from Japan's 2019 National Health and Nutrition Survey, Figure 36.
    private static let stepReferences: [(age: Int, steps: Double)] = [
        (30, 7_415), (50, 7_249), (65, 6_290), (75, 4_591)
    ]

    private static func stepReferenceAge(days: [Day]) -> Int? {
        let steps = days.compactMap(\.usableSteps)
        guard steps.count == dayCount, days.count == dayCount, Set(days.map(\.date)).count == dayCount else {
            return nil
        }
        let average = steps.reduce(0, +) / Double(dayCount)
        for (higher, lower) in zip(stepReferences, stepReferences.dropFirst()) {
            if average >= lower.steps {
                let fraction = max(0, (higher.steps - average) / (higher.steps - lower.steps))
                return Int((Double(higher.age) + fraction * Double(lower.age - higher.age)).rounded())
            }
        }
        return stepReferences.last?.age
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
    let requestBirthDateAccess: @Sendable () async throws -> Void
}
