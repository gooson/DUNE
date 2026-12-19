import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite("InBody local import")
@MainActor
struct InBodyImportStoreTests {
    @Test("Import stores full report, keeps skeletal muscle separate, and skips same-minute duplicate")
    func saveAndSkip() async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let measurement = InBodyMeasurement(date: date, values: [
            .weight: 75, .leanBodyMass: 58, .skeletalMuscleMass: 32, .bodyMassIndex: 24,
        ])
        let first = try await InBodyImportStore.save(measurements: [measurement], source: .pdf,
                                                     syncToHealthKit: false, context: context)
        #expect(first.savedCount == 1)
        let detail = try #require(context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).first)
        let body = try #require(context.fetch(FetchDescriptor<BodyCompositionRecord>()).first)
        #expect(detail.id == first.latestRecordID)
        #expect(detail.bodyRecordID == body.id)
        #expect(detail.measurement?.values[.skeletalMuscleMass] == 32)
        #expect(body.muscleMass == 58)
        #expect(detail.syncState == .notRequested)
        let second = try await InBodyImportStore.save(measurements: [measurement], source: .photo,
                                                      syncToHealthKit: false, context: context)
        #expect(second.savedCount == 0 && second.skippedCount == 1)
    }

    @Test("Matching traditional records gain missing common measurements without duplicate rows")
    func attachToExisting() async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let manual = BodyCompositionRecord(date: date, weight: 75, memo: "Existing")
        context.insert(manual)
        try context.save()
        let measurement = InBodyMeasurement(date: date, values: [.weight: 75, .bodyFatPercentage: 20, .leanBodyMass: 60, .skeletalMuscleMass: 34])
        let result = try await InBodyImportStore.save(measurements: [measurement], source: .photo, syncToHealthKit: false, context: context)
        #expect(result.savedCount == 1)
        #expect(try context.fetch(FetchDescriptor<BodyCompositionRecord>()).count == 1)
        #expect(manual.muscleMass == 60)
        let report = try #require(context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).first)
        #expect(report.bodyRecordID == manual.id)
        try await InBodyImportStore.delete(report, context: context)
        #expect(try context.fetch(FetchDescriptor<BodyCompositionRecord>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).isEmpty)
    }

    @Test("Invalid data rejects the complete batch before inserting any row")
    func invalidBatch() async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        await #expect(throws: InBodyImportError.self) {
            try await InBodyImportStore.save(measurements: [InBodyMeasurement(date: date, values: [.weight: 75]),
                InBodyMeasurement(date: date, values: [.weight: -1])], source: .photo, syncToHealthKit: false, context: container.mainContext)
        }
        #expect(try container.mainContext.fetch(FetchDescriptor<BodyCompositionRecord>()).isEmpty)
    }
}
