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

    @Test("Reimport fills only missing grades and preserves identity, body values and all sync states",
          arguments: [InBodySyncState.notRequested, .pending, .synced, .failed])
    func supplementPreservesRecord(syncState: InBodySyncState) async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        var old = InBodyMeasurement(date: date, values: [.weight: 75, .skeletalMuscleMass: 32, .bodyFatPercentage: 20])
        old.bmiGrade = .above
        old.muscleGrades = [.rightArm: .below]
        old.fatGrades = [.trunk: .above]
        let body = BodyCompositionRecord(date: date, weight: 75, memo: "Keep memo")
        context.insert(body)
        let detail = try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: old,
            source: .pdf, syncState: syncState, ownsBodyRecord: true)
        context.insert(detail)
        try context.save()
        let id = detail.id
        var incoming = old
        incoming.date = date.addingTimeInterval(1)
        incoming.values[.height] = 180
        incoming.bmiGrade = .standard
        incoming.bodyFatGrade = .standard
        incoming.muscleGrades = Dictionary(uniqueKeysWithValues: InBodyRegion.allCases.map { ($0, .standard) })
        incoming.fatGrades = Dictionary(uniqueKeysWithValues: InBodyRegion.allCases.map { ($0, .standard) })
        #expect(InBodyImportStore.reviewStatus(for: incoming, records: [detail], bodies: [body]) == .supplement)
        let result = try await InBodyImportStore.save(measurements: [incoming, incoming], source: .photo,
            syncToHealthKit: true, context: context)
        #expect(result.savedCount == 0 && result.updatedCount == 1 && result.skippedCount == 1)
        #expect(result.syncFailedCount == 0 && result.latestRecordID == id)
        var expected = old
        expected.bodyFatGrade = .standard
        for region in InBodyRegion.allCases {
            expected.muscleGrades[region] = old.muscleGrades[region] ?? .standard
            expected.fatGrades[region] = old.fatGrades[region] ?? .standard
        }
        #expect(detail.measurement == expected)
        #expect(detail.id == id && detail.bodyRecordID == body.id && detail.ownsBodyRecord)
        #expect(detail.source == .pdf && detail.syncState == syncState && detail.date == date)
        #expect(body.weight == 75 && body.bodyFatPercentage == nil && body.muscleMass == nil && body.memo == "Keep memo")
        let payload = detail.payload
        let retry = try await InBodyImportStore.save(measurements: [incoming], source: .photo,
            syncToHealthKit: true, context: context)
        #expect(retry.updatedCount == 0 && retry.skippedCount == 1 && retry.latestRecordID == nil)
        #expect(detail.payload == payload && detail.syncState == syncState)
        #expect(try context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<BodyCompositionRecord>()).count == 1)
    }

    @Test("Unsafe reimports skip without changing stored payloads", arguments: 0..<7)
    func unsafeReimport(variant: Int) async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        var old = InBodyMeasurement(date: date, values: [.weight: 75, .skeletalMuscleMass: 32, .bodyFatPercentage: 20])
        if variant == 4 { old.isHistorical = true }
        if variant == 6 { old.values[.skeletalMuscleMass] = nil }
        let body = BodyCompositionRecord(date: date, weight: 75)
        context.insert(body)
        let detail = try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: old, source: .pdf)
        context.insert(detail)
        var incoming = old
        incoming.isHistorical = false
        incoming.bmiGrade = .standard
        switch variant {
        case 0: incoming.values[.weight] = 76
        case 1: incoming.values = [.weight: 75]
        case 2:
            context.insert(try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: old, source: .photo))
        case 3: detail.payload = Data("invalid".utf8)
        case 5: context.delete(body)
        case 6: incoming.values[.skeletalMuscleMass] = 35
        default: break
        }
        try context.save()
        let payload = detail.payload
        let result = try await InBodyImportStore.save(measurements: [incoming], source: .photo,
            syncToHealthKit: true, context: context)
        #expect(result.savedCount == 0 && result.updatedCount == 0 && result.skippedCount == 1)
        #expect(detail.payload == payload && detail.syncState == .notRequested)
    }

    @Test("Legacy payload without assessment keys decodes and receives missing grades")
    func legacyPayload() async throws {
        let container = try ModelContainer(for: AppSchema.currentSchema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let measurement = InBodyMeasurement(date: Date(timeIntervalSince1970: 1_700_000_000),
            values: [.weight: 75, .skeletalMuscleMass: 32])
        _ = try await InBodyImportStore.save(measurements: [measurement], source: .pdf,
            syncToHealthKit: false, context: context)
        let detail = try #require(context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).first)
        var json = try #require(JSONSerialization.jsonObject(with: detail.payload) as? [String: Any])
        json.removeValue(forKey: "bmiGrade")
        json.removeValue(forKey: "bodyFatGrade")
        detail.payload = try JSONSerialization.data(withJSONObject: json)
        try context.save()
        var incoming = measurement
        incoming.bmiGrade = .standard
        incoming.bodyFatGrade = .below
        let result = try await InBodyImportStore.save(measurements: [incoming], source: .photo,
            syncToHealthKit: false, context: context)
        #expect(result.updatedCount == 1)
        #expect(detail.measurement?.bmiGrade == .standard && detail.measurement?.bodyFatGrade == .below)
    }

}
