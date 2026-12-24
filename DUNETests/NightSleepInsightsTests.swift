import Foundation
import Testing
@testable import DUNE

@Suite("NightSleepInsights")
struct NightSleepInsightsTests {
    private typealias Vital = NightSleepInsights.Vital
    private let calendar = Calendar(identifier: .gregorian)

    @Test("The 23 + 5 split follows local days across DST and averages only measured nights")
    func calendarCoverage() throws {
        var local = calendar
        local.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let today = try #require(local.date(from: DateComponents(year: 2026, month: 3, day: 11)))
        func date(_ offset: Int) throws -> Date {
            try #require(local.date(byAdding: .day, value: offset, to: today))
        }

        let trend = try NightSleepInsights.Trend(
            day: today.addingTimeInterval(30_000), calendar: local,
            minutesByDay: [date(-28): 60, date(-27): 420, date(-5): 480, date(-4): 390, today: 450, date(1): 90]
        )
        let first = try date(-27)
        let split = try date(-5)
        let recentStart = try date(-4)
        #expect(trend.days.count == 28)
        #expect(Set(trend.days.map(\.id)).count == 28)
        #expect(trend.previous.startDate == first)
        #expect(trend.previous.endDate == split)
        #expect(trend.recent.startDate == recentStart)
        #expect(trend.recent.endDate == today)
        #expect(trend.previous.recordedCount == 2)
        #expect(trend.previous.meanMinutes == 450)
        #expect(trend.recent.recordedCount == 2)
        #expect(trend.recent.meanMinutes == 420)
        #expect(trend.days.suffix(5).map(\.minutes) == [390, nil, nil, nil, 450])
        #expect(today.timeIntervalSince(recentStart) == 95 * 3_600)
    }

    @Test("Invalid durations leave gaps and a wholly missing period has no average")
    func invalidDurations() throws {
        let today = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let invalid = [0.0, -1, .infinity, .nan, 1_441]
        var minutes: [Date: Double] = [:]
        for (offset, value) in invalid.enumerated() {
            let date = try #require(calendar.date(byAdding: .day, value: -offset, to: today))
            minutes[date] = value
        }
        let trend = NightSleepInsights.Trend(day: today, calendar: calendar, minutesByDay: minutes)
        #expect(trend.days.allSatisfy { $0.minutes == nil })
        #expect(trend.recent.recordedCount == 0)
        #expect(trend.recent.meanMinutes == nil)
        #expect(trend.previous.meanMinutes == nil)
    }

    @Test("Current night stays out of the interpolated range and boundaries are inclusive")
    func percentileRange() {
        let history = (50...60).map(Double.init) + [.nan, .infinity, 19, 301]
        func heartRate(_ value: Double?) -> Vital {
            Vital(kind: .heartRate, current: value, history: history)
        }
        #expect(heartRate(200).range == 51...59)
        #expect(heartRate(200).status == .high)
        #expect(heartRate(50).status == .low)
        #expect(heartRate(51).status == .typical)
        #expect(heartRate(59).status == .typical)
        #expect(heartRate(nil).status == .unmeasured)
        #expect(heartRate(.nan).status == .unmeasured)
        #expect(heartRate(.infinity).status == .unmeasured)
        #expect(heartRate(301).status == .unmeasured)
    }

    @Test("Wrist temperature never exposes an absolute reading, including during calibration")
    func wristDeviation() {
        let sparse = [34.0, 35, 36, 34, 35, 36, 29, 43, .nan]
        let partial = Vital(kind: .wristTemperature, current: 36, history: sparse)
        #expect(partial.value == nil)
        #expect(partial.range == nil)
        #expect(partial.status == .calibrating)
        #expect(Vital(kind: .wristTemperature, current: nil, history: sparse).status == .unmeasured)
        let measured = Vital(kind: .wristTemperature, current: 36.5, history: sparse + [35])
        #expect(measured.value == 1.5)
        #expect(measured.range == -1...1)
        #expect(measured.status == .high)
    }

    @Test("One failed metric, a partial day, daytime samples and an isolated nap do not distort other nights")
    func bulkReads() async throws {
        let day = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let today = try #require(NightSleepTimeline.primary(stages: [stage(day, from: 1, to: 9)]))
        var history: [SleepQueryService.SourceStageDay] = []
        var heart: [VitalSample] = []
        var temperatures: [VitalSample] = []
        for distance in (1...8).reversed() {
            let date = try #require(calendar.date(byAdding: .day, value: -distance, to: day))
            let sleep = stage(date, from: 6, to: 13)
            let nap = stage(date, from: -6, to: -5)
            let source = VitalSourceDay(day: date, value: 480, measuredAt: sleep.endDate, adopted: [], overlaps: [])
            history.append(.init(source: source, stages: [nap, sleep], isComplete: distance != 8))
            heart.append(VitalSample(value: 200, date: nap.startDate))
            heart.append(VitalSample(value: 60, date: sleep.startDate))
            heart.append(VitalSample(value: 80, date: sleep.endDate.addingTimeInterval(-60)))
            temperatures.append(VitalSample(value: 35, date: sleep.endDate))
        }
        heart.append(VitalSample(value: 57, date: today.start))
        heart.append(VitalSample(value: .nan, date: today.start))
        heart.append(VitalSample(value: 301, date: today.start))
        heart.append(VitalSample(value: 120, date: today.end))
        temperatures.append(VitalSample(value: 35.5, date: today.end))
        let source = MockSource(days: history, samples: [
            .heartRate: heart, .wristTemperature: temperatures,
            .oxygenSaturation: [VitalSample(value: 0.96, date: today.start), VitalSample(value: 1.1, date: today.end)]
        ])

        let result = await NightSleepInsightsQueryService(source: source)
            .fetch(day: day, calendar: calendar, timeline: today, sleepMinutes: 475)
        #expect(result.vitals.map(\.kind) == Vital.Kind.allCases)
        #expect(result.vitals.map(\.status) == [.low, .unmeasured, .high, .calibrating, .high])
        #expect(result.vitals.map(\.value) == [57, nil, 0.5, 96, 475])
        #expect(result.vitals.first?.range == 70...70)
        #expect(result.vitals.last?.range == 420...420)
        #expect(result.trend.days.last?.minutes == 475)
        #expect(result.trend.days.compactMap(\.minutes).count == 8)
        #expect(await source.historyCalls == 1)
        let queried = await source.queries
        #expect(queried.count == 4)
        #expect(Set(queried) == Set(Vital.Kind.allCases.dropLast()))
    }

    @Test("History failure preserves this night's measurements and uses its timeline for a missing total")
    func unavailableHistory() async throws {
        let day = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let timeline = try #require(NightSleepTimeline.primary(stages: [stage(day, from: 2, to: 9)]))
        let source = MockSource(days: nil, samples: [
            .respiratoryRate: [VitalSample(value: 15, date: timeline.end), VitalSample(value: 61, date: timeline.end)],
            .wristTemperature: [VitalSample(value: 35, date: timeline.end)]
        ])
        let result = await NightSleepInsightsQueryService(source: source)
            .fetch(day: day, calendar: calendar, timeline: timeline, sleepMinutes: nil)
        #expect(result.vitals.map(\.status) == [.unmeasured, .calibrating, .calibrating, .unmeasured, .calibrating])
        #expect(result.vitals.map(\.value) == [nil, 15, nil, nil, 420])
        #expect(result.trend.recent.recordedCount == 1)
        #expect(result.trend.recent.meanMinutes == 420)
        #expect(result.trend.previous.meanMinutes == nil)
    }

    @Test("A total without stage times keeps its duration but never substitutes daytime samples")
    func totalOnly() async {
        let day = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 800_000_000))
        let source = MockSource(days: [], samples: [:])
        let result = await NightSleepInsightsQueryService(source: source)
            .fetch(day: day, calendar: calendar, timeline: nil, sleepMinutes: 320)
        #expect(result.vitals.dropLast().allSatisfy { $0.status == .unmeasured })
        #expect(result.vitals.last?.status == .calibrating)
        #expect(result.trend.recent.meanMinutes == 320)
        #expect(await source.queries.isEmpty)
    }

    private func stage(_ day: Date, from: Double, to: Double) -> SleepStage {
        SleepStage(stage: .core, duration: (to - from) * 3_600,
                   startDate: day.addingTimeInterval(from * 3_600), endDate: day.addingTimeInterval(to * 3_600))
    }

    private actor MockSource: NightSleepInsightsSource {
        enum Failure: Error { case unavailable }
        let days: [SleepQueryService.SourceStageDay]?
        let samplesByKind: [Vital.Kind: [VitalSample]]
        var queries: [Vital.Kind] = []
        var historyCalls = 0

        init(days: [SleepQueryService.SourceStageDay]?, samples: [Vital.Kind: [VitalSample]]) {
            self.days = days
            samplesByKind = samples
        }

        func history(start: Date, end: Date, calendar: Calendar) async throws -> [SleepQueryService.SourceStageDay] {
            historyCalls += 1
            guard let days else { throw Failure.unavailable }
            return days
        }

        func samples(for kind: Vital.Kind, start: Date, end: Date) async throws -> [VitalSample] {
            queries.append(kind)
            guard let values = samplesByKind[kind] else { throw Failure.unavailable }
            return values
        }
    }
}
