import Foundation
import Testing
@testable import DUNE

@Suite("Vital source quantity selection")
struct VitalSourceQueryServiceTests {
    @Test("Keeps the latest valid daily reading and only same-window other-source alternatives")
    func latestDailyMeasurementAndAlternatives() throws {
        let calendar = Calendar(identifier: .gregorian)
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
        let calendar = Calendar(identifier: .gregorian)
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
        let trace = SleepQueryService.sourceCoverageValue(
            adoptedMinutes: 60,
            sampleInterval: (start, twoHours),
            competingIntervals: [(start, oneHour)]
        )

        #expect(trace.adoptedMinutes == 60)
        #expect(trace.overlappedMinutes == 60)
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
