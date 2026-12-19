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
