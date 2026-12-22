import Foundation

/// Only a measurement that agrees with the original briefing can supply attribution.
struct BriefingEvidence: Codable, Equatable, Sendable {
    struct Source: Codable, Equatable, Sendable {
        let measuredAt: Date
        let names: [String]
    }

    enum Reading: Codable, Equatable, Sendable {
        case recorded(Double, Source?)
        case missing
        case unavailable

        enum Change: String {
            case changed, added, unchanged, missing, unavailable
        }

        func compared(to current: Reading) -> Change {
            switch (self, current) {
            case (.unavailable, _), (_, .unavailable): .unavailable
            case (_, .missing): .missing
            case (.missing, .recorded): .added
            case let (.recorded(original, oldSource), .recorded(value, source)):
                original != value || (oldSource != nil && source != nil && oldSource != source) ? .changed : .unchanged
            }
        }

        func preserving(_ original: Double?, metric: VitalSourceMetric) -> Reading {
            guard let original else { return self == .unavailable ? .unavailable : .missing }
            guard BriefingEvidence.isValid(original, metric: metric) else { return .unavailable }
            if case let .recorded(value, source) = self, value == original {
                return .recorded(original, source)
            }
            return .recorded(original, nil)
        }
    }

    let sleep: Reading
    let rhr: Reading
    let hrv: Reading

    subscript(metric: VitalSourceMetric) -> Reading {
        switch metric {
        case .sleep: sleep
        case .rhr: rhr
        case .hrv: hrv
        }
    }

    static let unavailable = Self(sleep: .unavailable, rhr: .unavailable, hrv: .unavailable)

    func preserving(_ data: MorningBriefingData) -> Self {
        Self(sleep: sleep.preserving(data.sleepDurationMinutes, metric: .sleep),
             rhr: rhr.preserving(data.rhrValue, metric: .rhr),
             hrv: hrv.preserving(data.hrvValue, metric: .hrv))
    }

    /// Source enrichment cannot replace a value or reinterpret a missing measurement.
    func addingSources(from observations: Self, asOf: Date) -> Self {
        func enriched(_ metric: VitalSourceMetric) -> Reading {
            guard case let .recorded(original, nil) = self[metric],
                  case let .recorded(value, source?) = observations[metric],
                  value == original, source.measuredAt <= asOf, !source.names.isEmpty else { return self[metric] }
            return .recorded(original, source)
        }
        return Self(sleep: enriched(.sleep), rhr: enriched(.rhr), hrv: enriched(.hrv))
    }

    static func reading(
        _ metric: VitalSourceMetric, days: [VitalSourceDay], asOf: Date, receivedThrough: Date, calendar: Calendar
    ) -> Reading {
        guard let selected = days.filter({
            calendar.isDate($0.day, inSameDayAs: asOf) && $0.measuredAt <= asOf
        }).max(by: { $0.measuredAt < $1.measuredAt }) else { return .missing }
        guard isValid(selected.value, metric: metric) else { return .unavailable }
        // A backdated measurement can reach Health after this briefing was opened.
        guard selected.adopted.allSatisfy({ ($0.receivedAt ?? .distantPast) <= receivedThrough }) else {
            return .recorded(selected.value, nil)
        }
        let names = Set(selected.adopted.map(\.source).filter { !$0.isEmpty }).sorted()
        let source = names.isEmpty ? nil : Source(measuredAt: selected.measuredAt, names: names)
        return .recorded(selected.value, source)
    }

    static func isValid(_ value: Double, metric: VitalSourceMetric) -> Bool {
        switch metric {
        case .sleep: (0...1440).contains(value)
        case .hrv: (1...500).contains(value)
        case .rhr: (20...300).contains(value)
        }
    }
}

struct BriefingSnapshot: Codable, Equatable, Identifiable, Sendable {
    let createdAt: Date
    let timeZone: TimeZone
    let condition: String
    let sections: BriefingTemplateEngine.Sections
    let evidence: BriefingEvidence

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    var day: Date { calendar.startOfDay(for: createdAt) }
    var id: String { Self.dayKey(createdAt, calendar: calendar) }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = calendar.timeZone
        let parts = local.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
