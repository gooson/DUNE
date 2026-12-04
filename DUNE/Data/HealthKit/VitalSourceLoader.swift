import Foundation

enum VitalSourceLoader {
    static func fetch(_ metric: VitalSourceMetric, now: Date) async throws -> [VitalSourceDay] {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"), let scenario = process.environment["DUNE_UI_VITAL_SOURCE"] {
            return fixture(metric, scenario: scenario, now: now)
        }
        #endif
        return try await VitalSourceQueryService(manager: .shared).fetch(metric, now: now)
    }

    #if DEBUG
    private static func fixture(_ metric: VitalSourceMetric, scenario: String, now: Date) -> [VitalSourceDay] {
        let calendar = Calendar.current
        let offsets: [Int]
        switch scenario {
        case "current": offsets = (0..<28).filter { $0 % 5 != 3 }
        case "forming": offsets = [0, 2, 4]
        case "stale": offsets = Array(2...15)
        default: return []
        }

        let base: Double
        switch metric {
        case .hrv: base = 44
        case .rhr: base = 55
        case .sleep: base = 420
        }

        return offsets.compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now)) else { return nil }
            let measured = min(calendar.date(bySettingHour: 5, minute: 58, second: 0, of: day) ?? day, now)
            let value = base + Double(offset.isMultiple(of: 2) ? -(offset % 5) : offset % 7)
            let start = metric == .sleep ? measured.addingTimeInterval(-value * 60) : measured
            let chosen = VitalSourceRecord(source: "Apple Health", device: "Apple Watch", value: value,
                                          start: start, end: measured, receivedAt: min(now, measured.addingTimeInterval(5400)))
            let other = VitalSourceRecord(source: "Sleep App", device: nil, value: value + 1,
                                         start: start.addingTimeInterval(-30), end: measured, receivedAt: nil)
            return VitalSourceDay(day: day, value: value, measuredAt: measured, adopted: [chosen], overlaps: [other])
        }
    }
    #endif
}
