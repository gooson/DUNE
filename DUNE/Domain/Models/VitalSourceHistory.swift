import Foundation

enum VitalSourceMetric: String, CaseIterable, Hashable, Sendable {
    case hrv, rhr, sleep
}

/// The measurement interval and optional receipt timestamp have different origins.
struct VitalSourceRecord: Hashable, Sendable {
    let source: String
    let device: String?
    let value: Double
    let start: Date
    let end: Date
    let receivedAt: Date?
}

struct VitalSourceDay: Hashable, Sendable {
    let day: Date
    let value: Double
    let measuredAt: Date
    let adopted: [VitalSourceRecord]
    let overlaps: [VitalSourceRecord]
}

struct VitalSourceHistory: Sendable {
    struct Point: Identifiable, Sendable {
        let day: Date
        let value: Double?
        var id: Date { day }
    }

    let latest: VitalSourceDay?
    let isStale: Bool
    let measuredDays: Int
    let range: ClosedRange<Double>?
    let week: [Point]

    init(days: [VitalSourceDay], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        var readings: [Date: VitalSourceDay] = [:]
        for reading in days where reading.value.isFinite && reading.value > 0 && reading.measuredAt <= now {
            let day = calendar.startOfDay(for: reading.day)
            guard day <= today else { continue }
            if let existing = readings[day], existing.measuredAt >= reading.measuredAt { continue }
            readings[day] = reading
        }

        latest = readings.max { $0.key < $1.key }?.value
        isStale = latest.map { !calendar.isDate($0.day, inSameDayAs: today) } ?? false

        let window = (-27...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let sorted = window.compactMap { readings[$0]?.value }.sorted()
        measuredDays = sorted.count
        if sorted.count >= 7 {
            func percentile(_ fraction: Double) -> Double {
                let position = Double(sorted.count - 1) * fraction
                let lower = Int(position)
                return sorted[lower] + (position - Double(lower)) * (sorted[Int(ceil(position))] - sorted[lower])
            }
            range = percentile(0.10)...percentile(0.90)
        } else {
            range = nil
        }
        week = window.suffix(7).map { Point(day: $0, value: readings[$0]?.value) }
    }
}
