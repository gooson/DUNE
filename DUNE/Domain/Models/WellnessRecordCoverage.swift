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
