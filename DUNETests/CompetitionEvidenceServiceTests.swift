import Foundation
import HealthKit
import SwiftData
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

    @Test("Linked samples can lack optional attribution but cannot contradict their workout")
    func linkedDistanceAttribution() throws {
        let workout = try #require(source(bundle: "dune"))
        #expect(workout.acceptsLinkedDistance(bundleID: "dune", productType: nil, device: nil, metadata: nil))
        #expect(workout.acceptsLinkedDistance(bundleID: "com.apple.health.watch", productType: "Watch10,1", device: device(), metadata: nil))
        #expect(!workout.acceptsLinkedDistance(bundleID: "other", productType: "Watch10,1", device: device(), metadata: nil))
        #expect(!workout.acceptsLinkedDistance(bundleID: "com.apple.health.watch", productType: "Watch10,1", device: nil, metadata: nil))
        #expect(!workout.acceptsLinkedDistance(bundleID: "dune", productType: "iPhone18,1", device: nil, metadata: nil))
        #expect(!workout.acceptsLinkedDistance(bundleID: "dune", productType: nil, device: device(model: "Other"), metadata: nil))
        #expect(!workout.acceptsLinkedDistance(bundleID: "dune", productType: nil, device: nil, metadata: [HKMetadataKeyWasUserEntered: true]))
    }

    @Test("5K eligibility accepts running regardless of indoor or outdoor location")
    func eligibleRun() {
        #expect(Service.isEligibleRun(.running))
        #expect(!Service.isEligibleRun(.walking))
        #expect(!Service.isEligibleRun(.cycling))
    }

    @Test("A known partial read window suppresses that metric for the week")
    func partialCoverage() {
        let week = CompetitionWeek.containing(Date(timeIntervalSinceReferenceDate: 0))
        #expect(Service.hasCoverage(from: nil, week: week))
        #expect(Service.hasCoverage(from: week.start, week: week))
        #expect(!Service.hasCoverage(from: week.start.addingTimeInterval(1), week: week))
    }

    @Test("Iron Total reads persisted completed sets independently of HealthKit")
    @MainActor
    func savedStrengthSets() async throws {
        let container = try ModelContainer(for: ExerciseRecord.self, WorkoutSet.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let store = CompetitionStrengthRecordStore()
        store.configure(container: container)
        let week = CompetitionWeek.containing(Date())
        let now = week.start.addingTimeInterval(100)
        let record = ExerciseRecord(date: week.start, exerciseType: "Bench")
        let completed = WorkoutSet(weight: 80, reps: 10, isCompleted: true, plannedReps: 12)
        record.sets = [completed, WorkoutSet(weight: 100, reps: 10, isCompleted: false)]
        container.mainContext.insert(record)
        try container.mainContext.save()
        let service = Service(strengthRecords: { try store.records(week: $0, now: $1) })
        let scores = try await service.fetchScores(week: week, now: now, events: [.ironTotal])
        #expect(scores.score(for: .ironTotal) == 800)
        #expect(scores.strength?.setCount == 1)
        #expect(scores.activityPoints == nil && scores.fiveKSeconds == nil)
        completed.weight = 75
        try container.mainContext.save()
        let corrected = try await service.fetchScores(week: week, now: now, events: [.ironTotal])
        #expect(corrected.score(for: .ironTotal) == 750)
        container.mainContext.delete(record)
        try container.mainContext.save()
        let empty = try await service.fetchScores(week: week, now: now, events: [.ironTotal])
        #expect(empty.strength?.contributions.isEmpty == true)
        #expect(empty.score(for: .ironTotal) == nil)
    }

    @Test("Iron Total marks a failed record read unavailable instead of returning a zero total")
    func strengthReadFailure() async throws {
        let week = CompetitionWeek.containing(Date())
        let service = Service(strengthRecords: { _, _ in throw CompetitionError.unavailable })
        let scores = try await service.fetchScores(week: week, now: week.start.addingTimeInterval(120), events: [.ironTotal])
        #expect(scores.strength == nil)
    }
}
