import Foundation
import Testing
@testable import DUNE

@Suite("Unified InBody body history")
struct InBodyUnifiedBodyHistoryTests {
    @Test("Mirrored HealthKit measurements are counted once while other values remain")
    func merge() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let local = [BodyCompositionSample(value: 70.2, date: date)]
        let remote = [
            BodyCompositionSample(value: 70.2, date: date.addingTimeInterval(2)),
            BodyCompositionSample(value: 71.2, date: date.addingTimeInterval(3)),
            BodyCompositionSample(value: 70.2, date: date.addingTimeInterval(120))
        ]
        let merged = InBodyUnifiedBodyHistory.merge(local: local, healthKit: remote)
        #expect(merged.count == 3)
        #expect(merged.map(\.value) == [70.2, 71.2, 70.2])
    }

    @Test("Sync identity wins over an edited value or timestamp without suppressing orphaned copies")
    func syncIdentityDeduplication() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let id = BodyCompositionWriteInput.syncIdentifier(recordID: UUID(), kind: .weight)
        let orphanID = BodyCompositionWriteInput.syncIdentifier(recordID: UUID(), kind: .weight)
        let remoteUUID = UUID()
        let local = [BodyCompositionSample(value: 70.2, date: date, syncIdentifier: id)]
        let remote = [
            BodyCompositionSample(value: 69.2, date: date.addingTimeInterval(-3600), syncIdentifier: id, syncVersion: 1),
            BodyCompositionSample(value: 70.2, date: date.addingTimeInterval(1), uuid: remoteUUID, sourceName: "Scale"),
            BodyCompositionSample(value: 70.2, date: date.addingTimeInterval(1), uuid: remoteUUID, sourceName: "Scale"),
            BodyCompositionSample(value: 70.2, date: date.addingTimeInterval(5), uuid: UUID(), sourceName: "Scale"),
            BodyCompositionSample(value: 70.3, date: date.addingTimeInterval(2), sourceName: "Scale"),
            BodyCompositionSample(value: 71.1, date: date, syncIdentifier: orphanID)
        ]
        let merged = InBodyUnifiedBodyHistory.merge(local: local, healthKit: remote)
        #expect(merged.count == 4)
        #expect(merged.contains { $0.syncIdentifier == orphanID })
        #expect(merged.contains { $0.value == 70.3 })
        #expect(merged.contains { $0.date == date.addingTimeInterval(5) })
        #expect(!merged.contains { $0.value == 69.2 })
    }

    @Test("A newer health card or equal latest value retains older InBody comparison and sparkline")
    @MainActor
    func localHistoryNotDiscardedByHealthCard() throws {
        let calendar = Calendar.current
        let now = Date()
        let dates = [calendar.date(byAdding: .day, value: -8, to: now)!, calendar.date(byAdding: .day, value: -1, to: now)!]
        let local = InBodyUnifiedBodyHistory(samples: [.bmi: [.init(value: 24.1, date: dates[0]), .init(value: 23.8, date: dates[1])]])
        for latestDate in [dates[1], now] {
            let metric = HealthMetric(id: "bmi", name: "BMI", value: 23.8, unit: "kg/m²", change: nil, date: latestDate, category: .bmi)
            let health = VitalCardData(id: "bmi", category: .bmi, section: .physical, title: "BMI", value: "23.8", unit: "kg/m²",
                change: nil, changeIsPositive: nil, sparklineData: [], metric: metric, lastUpdated: latestDate, isStale: false)
            let result = InBodyLocalHistorySnapshot.cards(healthCards: [health], comparisons: [:], history: local, now: now)
            let card = try #require(result.cards.first)
            #expect(card.lastUpdated == latestDate)
            #expect(card.sparklineData == (latestDate == now ? [24.1, 23.8, 23.8] : [24.1, 23.8]))
            #expect(result.comparisons[.bmi]?.previousValue == 24.1)
        }
    }

    @Test("Local imported BMI and traditional body records share the common metric snapshot")
    @MainActor
    func localSnapshot() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let body = BodyCompositionRecord(date: date, weight: 70.2, bodyFatPercentage: 17.8, muscleMass: 57.7)
        let report = try InBodyMeasurementRecord(bodyRecordID: body.id,
            measurement: InBodyMeasurement(date: date, values: [.weight: 70.2, .skeletalMuscleMass: 32.1, .leanBodyMass: 57.7, .bodyMassIndex: 23.2]),
            source: .photo)
        let history = InBodyLocalHistorySnapshot.make(records: [body], reports: [report])
        #expect(history.samples[.weight]?.first?.value == 70.2)
        #expect(history.samples[.leanBodyMass]?.first?.value == 57.7)
        #expect(history.samples[.bmi]?.first?.value == 23.2)
        let presentation = InBodyLocalHistorySnapshot.cards(healthCards: [], comparisons: [:], history: history)
        #expect(presentation.cards.count == 4)
        #expect(presentation.cards.first(where: { $0.category == .leanBodyMass })?.metric.value == 57.7)
    }
}
