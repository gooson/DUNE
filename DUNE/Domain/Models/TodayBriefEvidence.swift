import Foundation

/// The same date and adoption rules apply to the summary and its measurement links.
struct TodayBriefEvidence: Sendable {
    enum Source: Sendable {
        case reading(VitalSourceDay)
        case missing
        case unavailable

        var reading: VitalSourceDay? {
            guard case .reading(let reading) = self else { return nil }
            return reading
        }
    }

    struct SleepComparison: Sendable {
        let averageMinutes: Double
        let measuredDays: Int
        let differenceMinutes: Int
    }

    let sleep: Source
    let hrv: Source
    let restingHeartRate: Source
    let restingHeartRateRange: ClosedRange<Double>?
    let sleepComparison: SleepComparison?

    /// A nil source represents unavailable access or a failed read. An empty source is a successful read.
    init(day: Date, asOf: Date, calendar: Calendar, sleep: [VitalSourceDay]?, hrv: [VitalSourceDay]?, rhr: [VitalSourceDay]?) {
        let dayStart = calendar.startOfDay(for: day)
        let end = calendar.dateInterval(of: .day, for: dayStart)?.end ?? dayStart

        func history(_ days: [VitalSourceDay]) -> VitalSourceHistory {
            VitalSourceHistory(days: days.filter { $0.measuredAt < end }, now: asOf, calendar: calendar)
        }

        func source(_ days: [VitalSourceDay]?) -> Source {
            guard let days else { return .unavailable }
            guard let latest = history(days).latest,
                  calendar.isDate(latest.day, inSameDayAs: dayStart) else { return .missing }
            return .reading(latest)
        }

        self.sleep = source(sleep)
        self.hrv = source(hrv)
        restingHeartRate = source(rhr)
        restingHeartRateRange = restingHeartRate.reading.flatMap { _ in rhr.flatMap { history($0).range } }

        if let current = self.sleep.reading, let sleep,
           let firstBaselineDay = calendar.date(byAdding: .day, value: -14, to: dayStart) {
            let previous = sleep.filter {
                let readingDay = calendar.startOfDay(for: $0.day)
                return readingDay >= firstBaselineDay && readingDay < dayStart && $0.measuredAt < dayStart
                    && (0...1440).contains($0.value) && $0.value > 0
            }
            let measuredDays = Dictionary(grouping: previous) { calendar.startOfDay(for: $0.day) }
            let totals = measuredDays.values.compactMap { $0.max(by: { $0.measuredAt < $1.measuredAt })?.value }
            if !totals.isEmpty, (0...1440).contains(current.value) {
                let average = totals.reduce(0, +) / Double(totals.count)
                sleepComparison = .init(averageMinutes: average, measuredDays: totals.count,
                                        differenceMinutes: Int((current.value - average).rounded()))
            } else {
                sleepComparison = nil
            }
        } else {
            sleepComparison = nil
        }
    }
}

struct TodaySavedReadiness: Equatable, Sendable {
    let score: Int
    let date: Date

    init?(value: Double?, date: Date, day: Date, asOf: Date, calendar: Calendar) {
        guard date <= asOf, calendar.isDate(date, inSameDayAs: day),
              let value, (0...100).contains(value) else { return nil }
        score = Int(value.rounded())
        self.date = date
    }
}
