import Foundation
import HealthKit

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

extension WellnessRecordCoverageLoader {
    static var bodyAgeResearchAccess: WellnessBodyAgeResearchAccess? {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"),
           let scenario = process.environment["DUNE_UI_BODY_AGE"],
           scenario == "ready" || scenario == "sparse" {
            return .init(load: { bodyAgeFixture(sparse: scenario == "sparse") }, requestBirthDateAccess: {})
        }
        guard process.environment["DUNE_BODY_AGE_RESEARCH"] == "1" else { return nil }
        let model = process.environment["DUNE_BODY_AGE_MODEL"].flatMap(WellnessBodyAgeExperiment.Model.init)
        return .init(
            load: { await fetchBodyAge(model: model) },
            requestBirthDateAccess: { try await HealthKitManager.shared.requestBodyAgeBirthDateAccess() }
        )
        #else
        return nil
        #endif
    }

    #if DEBUG
    private static func bodyAgeFixture(sparse: Bool) -> WellnessBodyAgeExperiment {
        let window = Coverage.Window(now: .now)
        let steps: [Double] = [6_200, 7_000, 8_100, 9_000, 7_600, 7_200, 6_500]
        let days = zip(window.days.suffix(WellnessBodyAgeExperiment.dayCount), steps).enumerated().map { item in
            let missing = sparse && (item.offset == 1 || item.offset == 5)
            return WellnessBodyAgeExperiment.Day(
                date: item.element.0, steps: missing ? nil : item.element.1, watchHeartRateHours: missing ? 0 : 12
            )
        }
        let fixtureModel = WellnessBodyAgeExperiment.Model(configuration: "-2,1,0,0,10")
        return .init(chronologicalAge: 40, days: days, model: fixtureModel)
    }

    private static func fetchBodyAge(model: WellnessBodyAgeExperiment.Model?) async -> WellnessBodyAgeExperiment {
        let now = Date.now
        let window = Coverage.Window(now: now)
        let days = Array(window.days.suffix(WellnessBodyAgeExperiment.dayCount))
        let manager = HealthKitManager.shared
        guard let start = days.first, manager.isAvailable else {
            return .init(chronologicalAge: nil, days: [], model: model, inputReadFailed: true)
        }
        let birth = await manager.bodyAgeBirthDate()
        let age = birth.flatMap { WellnessBodyAgeExperiment.age(from: $0, on: now, timeZone: window.calendar.timeZone) }
        async let stepRecords = try? StepsQueryService(manager: manager).fetchStepsCollection(
            start: start, end: window.end, interval: DateComponents(day: 1)
        )
        async let heartRateHours = try? fetchWatchHeartRateHours(
            manager: manager, start: start, end: window.end, calendar: window.calendar
        )
        let (steps, hours) = await (stepRecords, heartRateHours)
        let stepsByDay = Dictionary((steps ?? []).map { ($0.date, $0.sum) }, uniquingKeysWith: { first, _ in first })
        let rows = days.map { day in
            WellnessBodyAgeExperiment.Day(
                date: day, steps: stepsByDay[day], watchHeartRateHours: hours.map { $0[day]?.count ?? 0 }
            )
        }
        return .init(chronologicalAge: age, days: rows, model: model, inputReadFailed: steps == nil || hours == nil)
    }

    private static func fetchWatchHeartRateHours(
        manager: HealthKitManager, start: Date, end: Date, calendar: Calendar
    ) async throws -> [Date: Set<Date>] {
        let heartRate = HKQuantityType(.heartRate)
        try await manager.ensureNotDenied(for: heartRate)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let query = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: heartRate, predicate: predicate)], sortDescriptors: []
        )
        let samples = try await manager.execute(query)
        var hours: [Date: Set<Date>] = [:]
        for sample in samples where sample.startDate >= start && sample.startDate < end {
            guard HeartRateQueryService.isWatchSource(
                productType: sample.sourceRevision.productType,
                bundleIdentifier: sample.sourceRevision.source.bundleIdentifier
            ), let hour = calendar.dateInterval(of: .hour, for: sample.startDate)?.start else { continue }
            hours[calendar.startOfDay(for: sample.startDate), default: []].insert(hour)
        }
        return hours
    }
    #endif
}
