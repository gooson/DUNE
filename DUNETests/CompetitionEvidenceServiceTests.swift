import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("CompetitionEvidenceService")
struct CompetitionEvidenceServiceTests {
    private typealias Service = CompetitionEvidenceService

    private func device(model: String = "Watch") -> HKDevice {
        HKDevice(
            name: nil, manufacturer: "Maker", model: model, hardwareVersion: nil,
            firmwareVersion: nil, softwareVersion: nil, localIdentifier: nil, udiDeviceIdentifier: nil
        )
    }

    private func source(
        bundle: String = "external", product: String? = "Watch10,1",
        model: String = "Watch", metadata: [String: Any]? = nil
    ) -> Service.Source? {
        Service.Source(
            bundleID: bundle, productType: product, device: device(model: model),
            metadata: metadata, appBundleID: "dune"
        )
    }

    @Test("Accept device-recorded workouts across apps and exclude ambiguous DUNE phone writes")
    func verifiedSources() {
        #expect(source(bundle: "dune") != nil)
        #expect(source(bundle: "dune.watchkitapp") != nil)
        #expect(source(bundle: "dune", product: "iPhone18,1") == nil)
        #expect(source(bundle: "dune", product: nil) == nil)
        #expect(source(bundle: "external", product: "iPhone18,1", model: "GPS watch") != nil)
        #expect(source(bundle: " ") == nil)
        #expect(source(model: "") == nil)
        #expect(Service.Source(bundleID: "external", productType: "Watch", device: nil, metadata: nil) == nil)
    }

    @Test("Reject manual or malformed flags on workouts and individual distance samples")
    func manualSources() {
        #expect(source(metadata: [HKMetadataKeyWasUserEntered: true]) == nil)
        #expect(source(metadata: [HKMetadataKeyWasUserEntered: "invalid"]) == nil)
        #expect(source(metadata: [HKMetadataKeyWasUserEntered: false]) == source())
    }

    @Test("Distances must share the workout's app, product and device")
    func sourceMismatch() {
        #expect(source() != source(bundle: "other"))
        #expect(source() != source(product: "Watch9,1"))
        #expect(source() != source(model: "Another device"))
    }

    @Test("5K eligibility requires explicit outdoor running")
    func outdoorRun() {
        let outdoor = [HKMetadataKeyIndoorWorkout: false]
        #expect(Service.isOutdoorRun(.running, metadata: outdoor))
        #expect(!Service.isOutdoorRun(.running, metadata: nil))
        #expect(!Service.isOutdoorRun(.running, metadata: [HKMetadataKeyIndoorWorkout: true]))
        #expect(!Service.isOutdoorRun(.walking, metadata: outdoor))
    }

    @Test("A known partial read window suppresses that metric for the week")
    func partialCoverage() {
        let week = CompetitionWeek.containing(Date(timeIntervalSinceReferenceDate: 0))
        #expect(Service.hasCoverage(from: nil, week: week))
        #expect(Service.hasCoverage(from: week.start, week: week))
        #expect(!Service.hasCoverage(from: week.start.addingTimeInterval(1), week: week))
    }
}
