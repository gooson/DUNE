import Foundation

protocol NightSleepInsightsSource: Sendable {
    func history(start: Date, end: Date, calendar: Calendar) async throws -> [SleepQueryService.SourceStageDay]
    func samples(for kind: NightSleepInsights.Vital.Kind, start: Date, end: Date) async throws -> [VitalSample]
}

struct NightSleepInsightsQueryService: Sendable {
    private typealias Vital = NightSleepInsights.Vital
    private let source: any NightSleepInsightsSource

    init(source: any NightSleepInsightsSource = HealthKitSource()) {
        self.source = source
    }

    func fetch(
        day: Date, calendar: Calendar, timeline: NightSleepTimeline?, sleepMinutes: Double?
    ) async -> NightSleepInsights {
        let today = calendar.startOfDay(for: day)
        let first = calendar.date(byAdding: .day, value: 1 - NightSleepInsights.Trend.dayCount, to: today) ?? today
        // Stop at midnight so yesterday's extended late-wake window is complete.
        // Never substitute a second HealthKit reading for the night already displayed.
        let history = (try? await source.history(start: first, end: today, calendar: calendar)) ?? []
        var nights: [Date: NightSleepTimeline] = [:]
        for entry in history where entry.isComplete {
            let date = entry.source.day
            guard !Task.isCancelled, date >= first, date < today,
                  let night = NightSleepTimeline.primary(stages: entry.stages),
                  night.end <= (timeline?.start ?? today),
                  Vital.Kind.sleepDuration.accepts(night.sleepDuration / 60) else { continue }
            nights[date] = night
        }

        var minutes = nights.mapValues { $0.sleepDuration / 60 }
        minutes[today] = sleepMinutes ?? timeline.map { $0.sleepDuration / 60 }
        let trend = NightSleepInsights.Trend(day: today, calendar: calendar, minutesByDay: minutes)
        let duration = Vital(kind: .sleepDuration, current: trend.days.last?.minutes,
                             history: trend.days.dropLast().compactMap(\.minutes))
        let kinds = Vital.Kind.allCases.filter { $0 != .sleepDuration }
        guard let timeline, !Task.isCancelled else {
            let missing = kinds.map { Vital(kind: $0, value: nil, range: nil) }
            return NightSleepInsights(vitals: missing + [duration], trend: trend)
        }

        let windows = nights.values.sorted { $0.start < $1.start } + [timeline]
        let start = windows.first?.start ?? timeline.start
        let readings = await withTaskGroup(of: Vital.self) { group in
            for kind in kinds {
                group.addTask { [source] in
                    let samples = (try? await source.samples(for: kind, start: start, end: timeline.end)) ?? []
                    return Self.vital(kind: kind, samples: samples, windows: windows)
                }
            }
            var byKind: [Vital.Kind: Vital] = [:]
            for await vital in group { byKind[vital.kind] = vital }
            return kinds.compactMap { byKind[$0] }
        }
        return NightSleepInsights(vitals: readings + [duration], trend: trend)
    }

    /// Both inputs are chronological. Consume each sample at most once, omitting daytime values.
    private static func vital(kind: Vital.Kind, samples: [VitalSample], windows: [NightSleepTimeline]) -> Vital {
        var index = 0
        let means: [Double?] = windows.map { night in
            var count = 0
            var total = 0.0
            while index < samples.count {
                let sample = samples[index]
                // HR buckets are timestamped at their start. Other samples use endDate,
                // including wrist temperature records ending exactly at final wake.
                if sample.date > night.end || (kind == .heartRate && sample.date == night.end) { break }
                index += 1
                guard sample.date >= night.start else { continue }
                let value = kind == .oxygenSaturation ? sample.value * 100 : sample.value
                guard kind.accepts(value) else { continue }
                total += value
                count += 1
            }
            return count > 0 ? total / Double(count) : nil
        }
        return Vital(kind: kind, current: means.last ?? nil, history: means.dropLast().compactMap { $0 })
    }

    private struct HealthKitSource: NightSleepInsightsSource {
        func history(start: Date, end: Date, calendar: Calendar) async throws -> [SleepQueryService.SourceStageDay] {
            // The source-provenance query has no simulator mock implementation.
            // Never mix the device's HealthKit history into a simulated current night.
            guard !SimulatorAdvancedMockDataModeStore.isEnabled else { return [] }
            return try await SleepQueryService(manager: .shared)
                .fetchSourceStageDays(start: start, end: end, calendar: calendar)
        }

        func samples(for kind: Vital.Kind, start: Date, end: Date) async throws -> [VitalSample] {
            let vitals = VitalsQueryService(manager: .shared)
            switch kind {
            case .heartRate:
                return try await HeartRateQueryService(manager: .shared).fetchHeartRateHistory(
                    start: start, end: end, interval: DateComponents(minute: 5)
                )
            case .respiratoryRate:
                return try await vitals.fetchRespiratoryRateCollection(start: start, end: end)
            case .wristTemperature:
                return try await vitals.fetchWristTemperatureCollection(start: start, end: end)
            case .oxygenSaturation:
                return try await vitals.fetchSpO2Collection(start: start, end: end)
            case .sleepDuration:
                return []
            }
        }
    }
}
