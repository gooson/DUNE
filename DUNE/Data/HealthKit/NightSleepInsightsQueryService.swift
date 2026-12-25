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

    /// Use the same wake-day ownership as history so a late wake never becomes tomorrow's nap.
    /// A limited-access night may still contain readable stages for the selected day.
    func fetchStages(day: Date, calendar: Calendar) async throws -> [SleepStage] {
        let today = calendar.startOfDay(for: day)
        if SimulatorAdvancedMockDataModeStore.isEnabled {
            return try await SleepQueryService(manager: .shared).fetchSleepStages(for: today)
        }
        guard let tomorrow = calendar.dateInterval(of: .day, for: today)?.end else { return [] }
        let days = try await source.history(start: today, end: tomorrow, calendar: calendar)
        return days.first { calendar.isDate($0.source.day, inSameDayAs: today) }?.stages ?? []
    }

    func fetch(
        day: Date, calendar: Calendar, timeline: NightSleepTimeline?, sleepMinutes: Double?,
        mirroredMinutes: [Date: Double]? = nil
    ) async -> NightSleepInsights {
        let today = calendar.startOfDay(for: day)
        if let mirroredMinutes {
            let trend = NightSleepInsights.Trend(day: today, calendar: calendar, minutesByDay: mirroredMinutes)
            return Self.withoutOvernightSamples(trend)
        }
        let first = calendar.startOfDay(for: calendar.date(
            byAdding: .day, value: 1 - NightSleepInsights.Trend.dayCount, to: today
        ) ?? today)
        // Stop at midnight so yesterday's extended late-wake window is complete.
        // Never substitute a second HealthKit reading for the night already displayed.
        let history = (try? await source.history(start: first, end: today, calendar: calendar)) ?? []
        var nights: [Date: NightSleepTimeline] = [:]
        for entry in history where entry.isComplete {
            let date = calendar.startOfDay(for: entry.source.day)
            guard !Task.isCancelled, date >= first, date < today,
                  let night = NightSleepTimeline.primary(stages: entry.stages),
                  night.end <= (timeline?.start ?? today),
                  Vital.Kind.sleepDuration.accepts(night.sleepDuration / 60) else { continue }
            nights[date] = night
        }

        var minutes = nights.mapValues { $0.sleepDuration / 60 }
        minutes[today] = sleepMinutes ?? timeline.map { $0.sleepDuration / 60 }
        let trend = NightSleepInsights.Trend(day: today, calendar: calendar, minutesByDay: minutes)
        let kinds = Vital.Kind.allCases.filter { $0 != .sleepDuration }
        guard let timeline, !Task.isCancelled else {
            return Self.withoutOvernightSamples(trend)
        }

        let windows = nights.values.sorted { $0.start < $1.start } + [timeline]
        let start = windows.first?.start ?? timeline.start
        let readings = await withTaskGroup(of: Vital.self) { group in
            for kind in kinds {
                group.addTask { [source] in
                    guard !Task.isCancelled else { return Vital(kind: kind, value: nil, range: nil) }
                    let samples = (try? await source.samples(for: kind, start: start, end: timeline.end)) ?? []
                    guard !Task.isCancelled else { return Vital(kind: kind, value: nil, range: nil) }
                    return Self.vital(kind: kind, samples: samples, windows: windows)
                }
            }
            var byKind: [Vital.Kind: Vital] = [:]
            for await vital in group { byKind[vital.kind] = vital }
            return kinds.compactMap { byKind[$0] }
        }
        return NightSleepInsights(vitals: readings + [Self.durationVital(trend)], trend: trend)
    }

    private static func withoutOvernightSamples(_ trend: NightSleepInsights.Trend) -> NightSleepInsights {
        let vitals = Vital.Kind.allCases.map { kind in
            kind == .sleepDuration ? durationVital(trend) : Vital(kind: kind, value: nil, range: nil)
        }
        return NightSleepInsights(vitals: vitals, trend: trend)
    }

    private static func durationVital(_ trend: NightSleepInsights.Trend) -> Vital {
        Vital(kind: .sleepDuration, current: trend.days.last?.minutes,
              history: trend.days.dropLast().compactMap(\.minutes))
    }

    /// Both inputs are chronological. Consume each sample at most once, omitting daytime values.
    private static func vital(kind: Vital.Kind, samples: [VitalSample], windows: [NightSleepTimeline]) -> Vital {
        var index = 0
        let means: [Double?] = windows.map { night in
            var count = 0
            var total = 0.0
            while index < samples.count {
                let sample = samples[index]
                // Heart rate uses raw startDate. Other samples use endDate,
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
            if kind == .heartRate {
                return try await HeartRateQueryService(manager: .shared).fetchRawHeartRateSamples(start: start, end: end)
            }
            return try await VitalsQueryService(manager: .shared).fetchSleepSamples(for: kind, start: start, end: end)
        }
    }
}
