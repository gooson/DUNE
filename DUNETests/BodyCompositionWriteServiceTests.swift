import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("BodyCompositionWriteInput")
struct BodyCompositionWriteServiceTests {
    @Test("makeSamples builds HealthKit quantity samples for entered measurements")
    func makeSamplesBuildsExpectedTypes() {
        let date = Date(timeIntervalSince1970: 1_234)
        let recordID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let input = BodyCompositionWriteInput(
            date: date,
            weight: 72.5,
            bodyFatPercentage: 18.0,
            leanBodyMass: 31.2
        )

        let samples = input.makeSamples(recordID: recordID, syncVersion: 42)

        #expect(samples.count == 3)
        #expect(samples[0].sampleType == HKQuantityType(.bodyMass))
        #expect(samples[0].quantity.doubleValue(for: .gramUnit(with: .kilo)) == 72.5)
        #expect(samples[0].metadata?[HKMetadataKeySyncIdentifier] as? String == "\(BodyCompositionWriteInput.syncIdentifierPrefix).11111111-2222-3333-4444-555555555555.weight")
        #expect(samples[0].metadata?[HKMetadataKeySyncVersion] as? NSNumber == NSNumber(value: 42))
        #expect(samples[1].sampleType == HKQuantityType(.bodyFatPercentage))
        #expect(samples[1].quantity.doubleValue(for: .percent()) == 0.18)
        #expect(samples[2].sampleType == HKQuantityType(.leanBodyMass))
        #expect(samples[2].quantity.doubleValue(for: .gramUnit(with: .kilo)) == 31.2)
    }

    @Test("makeSamples skips nil measurements")
    func makeSamplesSkipsNilValues() {
        let input = BodyCompositionWriteInput(
            date: Date(),
            weight: nil,
            bodyFatPercentage: 21.5,
            leanBodyMass: nil
        )

        let samples = input.makeSamples(recordID: UUID(), syncVersion: 7)

        #expect(samples.count == 1)
        #expect(samples[0].sampleType == HKQuantityType(.bodyFatPercentage))
        #expect(samples[0].quantity.doubleValue(for: .percent()) == 0.215)
    }

    @Test("activeSampleKinds only includes entered measurements")
    func activeSampleKindsExcludeEmptyFields() {
        let input = BodyCompositionWriteInput(
            date: Date(),
            weight: 72.0,
            bodyFatPercentage: nil,
            leanBodyMass: 29.5
        )

        #expect(input.activeSampleKinds == [.weight, .leanBodyMass])
    }
}

extension BodyCompositionWriteServiceTests {
    @Test("Imported HealthKit values reuse same-minute matches and update only owned stale samples")
    func importedDecisionPreservesOtherSources() throws {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_700_000_030)
        func weight(_ value: Double, _ date: Date, _ recordID: UUID = UUID()) throws -> HKQuantitySample {
            try #require(BodyCompositionWriteInput(date: date, weight: value, bodyFatPercentage: nil,
                leanBodyMass: nil).makeSamples(recordID: recordID).first)
        }
        let proposed = try weight(74.2, date, id)
        let external = try weight(74.2, date.addingTimeInterval(5))
        let otherTime = try weight(74.2, date.addingTimeInterval(120))
        let different = try weight(74.3, date)
        let staleOwned = try weight(73.9, date.addingTimeInterval(-86_400), id)
        let exactOwned = try weight(74.2, date, id)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: []) == .save)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: [external]) == .reuse)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: [otherTime, different]) == .save)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: [staleOwned]) == .save)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: [staleOwned, external]) == .removeStaleOwned)
        #expect(BodyCompositionWriteService.importedDecision(proposed: proposed, existing: [exactOwned, external]) == .reuse)
    }

    @Test("InBody BMI and height use HealthKit canonical units and stable identifiers")
    func inBodyAdditionalSamples() {
        let id = UUID(uuidString: "ABABABAB-1111-2222-3333-444444444444")!
        let input = BodyCompositionWriteInput(date: Date(timeIntervalSince1970: 1000),
                                              weight: nil, bodyFatPercentage: nil, leanBodyMass: nil,
                                              bodyMassIndex: 22.4, height: 172.5)
        let samples = input.makeSamples(recordID: id, syncVersion: 1)
        #expect(samples.count == 2)
        #expect(samples[0].sampleType == HKQuantityType(.bodyMassIndex))
        #expect(samples[0].quantity.doubleValue(for: .count()) == 22.4)
        #expect(samples[1].sampleType == HKQuantityType(.height))
        #expect(samples[1].quantity.doubleValue(for: .meter()) == 1.725)
        #expect(samples[1].metadata?[HKMetadataKeySyncIdentifier] as? String ==
                BodyCompositionWriteInput.syncIdentifier(recordID: id, kind: .height))
    }
}
