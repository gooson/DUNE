import Foundation

struct NightSleepInsights: Sendable {
    let vitals: [Vital]
    let trend: Trend

    struct Vital: Identifiable, Sendable {
        enum Kind: String, CaseIterable, Sendable {
            case heartRate, respiratoryRate, wristTemperature, oxygenSaturation, sleepDuration

            /// Nightly inputs use absolute °C and percentage points. Only deviations leave the model.
            func accepts(_ input: Double) -> Bool {
                guard input.isFinite else { return false }
                switch self {
                case .heartRate: return (20...300).contains(input)
                case .respiratoryRate: return (4...60).contains(input)
                case .wristTemperature: return (30...42).contains(input)
                case .oxygenSaturation: return (70...100).contains(input)
                case .sleepDuration: return input > 0 && input <= 1_440
                }
            }
        }

        enum Status: String, Sendable {
            case unmeasured, calibrating, low, typical, high
        }

        var id: Kind { kind }
        let kind: Kind
        let value: Double?
        let range: ClosedRange<Double>?
        let isMeasured: Bool

        var status: Status {
            guard isMeasured else { return .unmeasured }
            guard let value, let range else { return .calibrating }
            if value < range.lowerBound { return .low }
            if value > range.upperBound { return .high }
            return .typical
        }

        init(kind: Kind, value: Double?, range: ClosedRange<Double>?, isMeasured: Bool = false) {
            self.kind = kind
            self.value = value
            self.range = range
            self.isMeasured = isMeasured || value != nil
        }

        /// One observation per previous night, regardless of how many samples the device took.
        init(kind: Kind, current: Double?, history: [Double]) {
            let observed = current.flatMap { kind.accepts($0) ? $0 : nil }
            let sorted = history.filter(kind.accepts).sorted()
            guard sorted.count >= 7 else {
                self.init(kind: kind, value: kind == .wristTemperature ? nil : observed,
                          range: nil, isMeasured: observed != nil)
                return
            }

            // Same interpolated 10th–90th percentiles as VitalSourceHistory.
            let offset = kind == .wristTemperature ? sorted.reduce(0, +) / Double(sorted.count) : 0
            func percentile(_ fraction: Double) -> Double {
                let position = Double(sorted.count - 1) * fraction
                let lower = Int(position)
                let span = sorted[Int(ceil(position))] - sorted[lower]
                return sorted[lower] + (position - Double(lower)) * span - offset
            }
            self.init(kind: kind, value: observed.map { $0 - offset }, range: percentile(0.10)...percentile(0.90))
        }
    }

    struct Trend: Sendable {
        static let dayCount = 28
        private static let recentCount = 5

        struct Day: Identifiable, Sendable {
            var id: Date { date }
            let date: Date
            let minutes: Double?
        }

        struct Summary: Sendable {
            let startDate: Date
            let endDate: Date
            let recordedCount: Int
            let meanMinutes: Double?

            fileprivate init(days: ArraySlice<Day>, fallback: Date) {
                startDate = days.first?.date ?? fallback
                endDate = days.last?.date ?? fallback
                let values = days.compactMap(\.minutes)
                recordedCount = values.count
                meanMinutes = values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
            }
        }

        let days: [Day]
        let previous: Summary
        let recent: Summary

        /// Keys are local wake-day starts. Keep missing calendar days as empty columns.
        init(day: Date, calendar: Calendar, minutesByDay: [Date: Double]) {
            let today = calendar.startOfDay(for: day)
            days = (1 - Self.dayCount...0).compactMap { offset -> Day? in
                guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
                let key = calendar.startOfDay(for: date)
                let minutes = minutesByDay[key].flatMap { Vital.Kind.sleepDuration.accepts($0) ? $0 : nil }
                return Day(date: key, minutes: minutes)
            }
            previous = Summary(days: days.dropLast(Self.recentCount), fallback: today)
            recent = Summary(days: days.suffix(Self.recentCount), fallback: today)
        }
    }
}
