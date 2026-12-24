import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("Vital source quantity selection")
struct VitalSourceQueryServiceTests {
    @Test("Keeps the latest valid daily reading and only same-window other-source alternatives")
    func latestDailyMeasurementAndAlternatives() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 4)))
        let early = candidate("Zeta", sourceID: "zeta", value: 40, at: day.addingTimeInterval(3_600))
        let selected = candidate("Zeta", sourceID: "zeta", value: 44, at: day.addingTimeInterval(7_200))
        let alternative = candidate("Alpha", sourceID: "alpha", value: 46, at: selected.record.start.addingTimeInterval(-60))
        let sameSource = candidate("Zeta", sourceID: "zeta", value: 43, at: day.addingTimeInterval(7_190))
        let outsideWindow = candidate("Gamma", sourceID: "gamma", value: 48, at: selected.record.start.addingTimeInterval(-61))

        let result = VitalSourceQueryService.dailyQuantityReadings(
            from: [early, alternative, selected, sameSource, outsideWindow],
            calendar: calendar
        )

        #expect(result.count == 1)
        #expect(result[0].value == 44)
        #expect(result[0].measuredAt == selected.record.start)
        #expect(result[0].adopted.map(\.source) == ["Zeta"])
        #expect(result[0].overlaps.map(\.source) == ["Alpha"])
    }

    @Test("Same-time source ties are deterministic and calendar days remain separate")
    func deterministicTieAndSeparateDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 4)))
        let alpha = candidate("Alpha", sourceID: "a", value: 52, at: day.addingTimeInterval(1_000))
        let zeta = candidate("Zeta", sourceID: "z", value: 55, at: day.addingTimeInterval(1_000))
        let prior = candidate("Prior", sourceID: "p", value: 49, at: day.addingTimeInterval(-86_400))

        let result = VitalSourceQueryService.dailyQuantityReadings(
            from: [zeta, prior, alpha],
            calendar: calendar
        )

        #expect(result.count == 2)
        #expect(result[0].value == 49)
        #expect(result[1].value == 52)
        #expect(result[1].adopted.map(\.source) == ["Alpha"])
        #expect(result[1].overlaps.map(\.source) == ["Zeta"])
    }

    @Test("Sleep source trace records both a clipped contribution and its covered overlap")
    func partialSleepCoverageTrace() throws {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let oneHour = start.addingTimeInterval(3_600)
        let twoHours = start.addingTimeInterval(7_200)
        let overlapping = SleepQueryService.discardedSleepIntervals(
            within: (start, twoHours), adopted: [(oneHour, twoHours)], competing: [(start, twoHours)]
        )

        #expect(overlapping.count == 1)
        #expect(overlapping.first?.0 == start)
        #expect(overlapping.first?.1 == oneHour)
    }

    @Test("HealthKit accepts the historical sleep predicate and matches only asleep stages before the cutoff")
    func historicalSleepPredicateIsAccepted() {
        let cutoff = Date(timeIntervalSince1970: 1_798_000_000)
        let predicate = VitalSourceQueryService.historicalSleepPredicate(start: nil, end: cutoff)
        let sleepType = HKCategoryType(.sleepAnalysis)
        let descriptor = HKQueryDescriptor(sampleType: sleepType, predicate: predicate)
        #expect(descriptor.sampleType == sleepType)

        func matches(_ stage: HKCategoryValueSleepAnalysis, start: Date) -> Bool {
            predicate.evaluate(with: [
                HKPredicateKeyPathCategoryValue: stage.rawValue,
                "startDate": start
            ])
        }

        let earlier = cutoff.addingTimeInterval(-3_600)
        for stage: HKCategoryValueSleepAnalysis in [.asleepUnspecified, .asleepCore, .asleepDeep, .asleepREM] {
            #expect(matches(stage, start: earlier))
        }
        #expect(!matches(.awake, start: earlier))
        #expect(!matches(.inBed, start: earlier))
        #expect(!matches(.asleepCore, start: cutoff))
    }

    @Test("Historical late-wake stages remain on one complete wake day")
    func historicalLateWakeDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let samples = [
            sleepSample(start: day.addingTimeInterval(-3_600), end: day.addingTimeInterval(12 * 3_600)),
            sleepSample(start: day.addingTimeInterval(12 * 3_600), end: day.addingTimeInterval(13 * 3_600))
        ]
        let service = SleepQueryService(manager: .shared)
        let readings = try service.vitalSourceDays(
            from: samples, start: day, end: day.addingTimeInterval(2 * 86_400), calendar: calendar
        )
        #expect(readings.count == 1)
        #expect(readings.first?.day == day)
        #expect(readings.first?.value == 840)
        #expect(readings.first?.adopted.count == 2)
    }

    @Test("The first requested day does not count a preceding day's late-wake tail")
    func precedingDayOwnsContinuation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let samples = [
            sleepSample(start: day.addingTimeInterval(-3_600), end: day.addingTimeInterval(12 * 3_600)),
            sleepSample(start: day.addingTimeInterval(12 * 3_600), end: day.addingTimeInterval(13 * 3_600))
        ]
        let readings = try SleepQueryService(manager: .shared).vitalSourceDays(
            from: samples, start: day.addingTimeInterval(86_400),
            end: day.addingTimeInterval(2 * 86_400), calendar: calendar
        )
        #expect(readings.isEmpty)
    }

    @Test("A skipped midnight does not move the following sleep history days away from their starts")
    func sleepHistoryUsesDayStartsAfterSkippedMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 5)))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 9)))
        let days = SleepQueryService.sleepHistoryDays(start: start, end: end, calendar: calendar)

        #expect(days.map { calendar.component(.day, from: $0) } == [5, 6, 7, 8])
        #expect(days.map { calendar.component(.hour, from: $0) } == [0, 1, 0, 0])
        #expect(days.allSatisfy { $0 == calendar.startOfDay(for: $0) })
    }

    @Test("Clipped sleep intervals preserve the source shown when a stage is selected")
    func retainedSleepStagePreservesSourceName() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let sample = sleepSample(start: day.addingTimeInterval(-3_600), end: day.addingTimeInterval(7 * 3_600))
        let boundary = day.addingTimeInterval(3 * 3_600)
        let retained = try SleepQueryService(manager: .shared).sourceStageDays(
            from: [sample], start: day, end: day.addingTimeInterval(86_400), calendar: calendar, limitedStart: boundary
        )
        let stage = try #require(retained.first?.stages.first)
        #expect(stage.startDate == boundary)
        #expect(stage.sourceName == sample.sourceRevision.source.name)
    }

    @Test("Limited sleep access retains only the visible part of a crossing interval")
    func limitedSleepInterval() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let sample = sleepSample(start: day.addingTimeInterval(-3_600), end: day.addingTimeInterval(7 * 3_600))
        let readings = try SleepQueryService(manager: .shared).vitalSourceDays(
            from: [sample], start: day, end: day.addingTimeInterval(86_400),
            calendar: calendar, limitedStart: day.addingTimeInterval(3 * 3_600)
        )
        #expect(readings.first?.value == 240)
        #expect(readings.first?.adopted.first?.value == 240)
        #expect(readings.first?.adopted.first?.start == day.addingTimeInterval(3 * 3_600))
    }

    @Test("Fully adopted samples are never also disclosed as overlapping alternatives")
    func fullyAdoptedSleepHasNoAlternative() {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let end = start.addingTimeInterval(3_600)
        let overlapping = SleepQueryService.discardedSleepIntervals(
            within: (start, end), adopted: [(start, end)], competing: [(start, end)]
        )
        #expect(overlapping.isEmpty)
    }

    @Test("Sleep totals exceeding a full day are excluded from the personal range")
    func invalidSleepTotalIsExcluded() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let samples = [
            sleepSample(start: day.addingTimeInterval(-3_600), end: day.addingTimeInterval(12 * 3_600)),
            sleepSample(start: day.addingTimeInterval(-3_000), end: day.addingTimeInterval(12 * 3_600))
        ]
        let readings = try SleepQueryService(manager: .shared).vitalSourceDays(
            from: samples, start: day, end: day.addingTimeInterval(86_400), calendar: calendar
        )
        #expect(readings.isEmpty)
    }

    private func sleepSample(start: Date, end: Date) -> HKCategorySample {
        HKCategorySample(
            type: HKCategoryType(.sleepAnalysis), value: HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            start: start, end: end
        )
    }

    private func candidate(
        _ source: String,
        sourceID: String,
        value: Double,
        at date: Date
    ) -> VitalSourceQueryService.QuantityCandidate {
        let record = VitalSourceRecord(
            source: source,
            device: nil,
            value: value,
            start: date,
            end: date,
            receivedAt: nil
        )
        return VitalSourceQueryService.QuantityCandidate(
            record: record,
            sourceID: sourceID,
            uuid: UUID()
        )
    }
}
