import Foundation

enum VitalSourceLoader {
    static func fetch(_ metric: VitalSourceMetric, now: Date) async throws -> [VitalSourceDay] {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"), let scenario = process.environment["DUNE_UI_VITAL_SOURCE"] {
            // Keep this fixture's readings anchored to today even when Today requests a past date.
            let isHistoricalBrief = scenario.hasPrefix("today-brief") && !Calendar.current.isDateInToday(now)
            return fixture(metric, scenario: scenario, now: isHistoricalBrief ? .now : now)
        }
        if let mock = SimulatorAdvancedMockDataProvider.current(referenceDate: now) {
            return mockReadings(metric, from: mock, now: now)
        }
        #endif
        return try await VitalSourceQueryService(manager: .shared).fetch(metric, now: now)
    }

    #if DEBUG
    private static func mockReadings(
        _ metric: VitalSourceMetric,
        from mock: SimulatorAdvancedMockDataSet,
        now: Date
    ) -> [VitalSourceDay] {
        let calendar = Calendar.current
        let snapshot = mock.sharedHealthSnapshot

        func reading(day: Date, value: Double, start: Date, end: Date) -> VitalSourceDay {
            let source = VitalSourceRecord(source: String(localized: "Simulator sample"), device: nil,
                                           value: value, start: start, end: end, receivedAt: nil)
            return VitalSourceDay(day: calendar.startOfDay(for: day), value: value,
                                  measuredAt: end, adopted: [source], overlaps: [])
        }

        switch metric {
        case .hrv:
            return snapshot.hrvSamples.map { reading(day: $0.date, value: $0.value, start: $0.date, end: $0.date) }
        case .rhr:
            let daily = snapshot.rhrCollection.map { (date: $0.date, value: $0.average) }
            let values = daily + (snapshot.latestRHR.map { [(date: $0.date, value: $0.value)] } ?? [])
            return values.map { reading(day: $0.date, value: $0.value, start: $0.date, end: $0.date) }
        case .sleep:
            // The simulator's daily totals do not carry measurement intervals.
            // Source details use the stages provided by the fixture.
            let today = calendar.startOfDay(for: mock.referenceDate)
            let recent = [today, calendar.date(byAdding: .day, value: -1, to: today)].compactMap { $0 }
            let byDay = recent.map { (date: $0, stages: mock.sleepStages(for: $0)) }
            let sessions = byDay + (snapshot.latestSleepStages.map { [($0.date, $0.stages)] } ?? [])
            return sessions.compactMap { session in
                let asleep = session.stages.filter { $0.stage != .awake && $0.endDate <= now }
                guard let result = SleepSummary(stages: asleep, date: session.date),
                      let start = asleep.map(\.startDate).min(), let end = asleep.map(\.endDate).max()
                else { return nil }
                return reading(day: session.date, value: result.totalSleepMinutes, start: start, end: end)
            }
        }
    }

    private static func fixture(_ metric: VitalSourceMetric, scenario: String, now: Date) -> [VitalSourceDay] {
        let calendar = Calendar.current
        let offsets: [Int]
        switch scenario {
        case "current": offsets = (0..<28).filter { $0 % 5 != 3 }
        case "forming", "coverage-partial", "coverage-limited": offsets = [0, 2, 4]
        case "stale": offsets = Array(2...15)
        case "today-brief": offsets = Array(0...15)
        case "today-brief-empty-today": offsets = Array(1...15)
        case "today-brief-partial": offsets = Array((metric == .hrv ? 1 : 0)...15)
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
            let value: Double
            if scenario.hasPrefix("today-brief"), metric == .sleep {
                value = offset == 0 ? 402 : 440
            } else {
                value = base + Double(offset.isMultiple(of: 2) ? -(offset % 5) : offset % 7)
            }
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
