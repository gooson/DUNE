import Foundation

enum WellnessRecordCoverageLoader {
    typealias Coverage = WellnessRecordCoverage

    static func fetch(now: Date = .now) async throws -> Coverage {
        let window = Coverage.Window(now: now)
        return try await withThrowingTaskGroup(of: (Coverage.Metric, Coverage.History).self) { group in
            for metric in Coverage.Metric.allCases {
                group.addTask {
                    do {
                        let readings = try await fetch(metric, window: window)
                        try Task.checkCancellation()
                        return (metric, .init(readings: readings, window: window))
                    } catch {
                        try Task.checkCancellation()
                        return (metric, .unavailable)
                    }
                }
            }
            var histories: [Coverage.Metric: Coverage.History] = [:]
            for try await (metric, history) in group {
                histories[metric] = history
            }
            try Task.checkCancellation()
            return Coverage(window: window, histories: histories)
        }
    }

    private static func fetch(_ metric: Coverage.Metric, window: Coverage.Window) async throws -> [Coverage.Reading] {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"), let scenario = process.environment["DUNE_UI_VITAL_SOURCE"] {
            if scenario == "coverage-partial", metric == .rhr { throw QueryError.unavailable }
            if metric == .steps {
                return window.days.suffix(4).map {
                    .init(day: $0, measuredAt: $0, value: 6_400, sources: [])
                }
            }
            if metric == .vo2max {
                guard scenario == "forming" else { return [] }
                return [.init(day: window.lastDay, measuredAt: window.lastDay, value: 38.5,
                              sources: ["Apple Watch · Apple Health"])]
            }
        }
        #endif
        guard HealthKitManager.shared.isAvailable else { throw QueryError.unavailable }

        switch metric {
        case .sleep, .rhr:
            // The vital reader uses the reference date as both its inclusive last day
            // and its upper timestamp. End just before the start of today.
            let lastInstant = Date(timeIntervalSinceReferenceDate: window.end.timeIntervalSinceReferenceDate.nextDown)
            let days = try await VitalSourceLoader.fetch(metric == .sleep ? .sleep : .rhr, now: lastInstant)
            return days.map { day in
                let sources = day.adopted.map { record in
                    [record.device, record.source].compactMap { $0 }.joined(separator: " · ")
                }
                return .init(day: day.day, measuredAt: day.measuredAt, value: day.value, sources: Array(Set(sources)).sorted())
            }
        case .steps:
            let steps = try await StepsQueryService(manager: .shared).fetchStepsCollection(
                start: window.start, end: window.end, interval: DateComponents(day: 1)
            )
            return steps.map { .init(day: $0.date, measuredAt: $0.date, value: $0.sum, sources: []) }
        case .vo2max:
            let samples = try await VitalsQueryService(manager: .shared).fetchVO2MaxHistory(start: window.start, end: window.end)
            return samples.map { sample in
                let source = [sample.deviceName, sample.sourceName].compactMap { $0 }.joined(separator: " · ")
                return .init(day: sample.date, measuredAt: sample.date, value: sample.value,
                             sources: source.isEmpty ? [] : [source])
            }
        }
    }

    private enum QueryError: Error { case unavailable }
}
