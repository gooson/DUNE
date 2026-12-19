import Foundation
import SwiftData

struct InBodyImportResult: Sendable {
    let savedCount: Int
    let skippedCount: Int
    let syncFailedCount: Int
    let latestRecordID: UUID?
}

@MainActor
enum InBodyImportStore {
    static func save(measurements: [InBodyMeasurement], source: InBodyImportSource,
                     syncToHealthKit: Bool, context: ModelContext) async throws -> InBodyImportResult {
        guard !measurements.isEmpty, measurements.allSatisfy({ $0.isValid() }) else {
            throw InBodyImportError.invalidMeasurement
        }
        var skippedCount = 0
        var syncFailedCount = 0
        var inserted: [InBodyMeasurementRecord] = []
        var dates = Set(try context.fetch(FetchDescriptor<InBodyMeasurementRecord>()).map { minute($0.date) })
        var bodies = try context.fetch(FetchDescriptor<BodyCompositionRecord>())
        try context.transaction {
            for measurement in measurements {
                guard let date = measurement.date else { throw InBodyImportError.invalidMeasurement }
                let key = minute(date)
                guard !dates.contains(key) else { skippedCount += 1; continue }
                let weight = measurement.values[.weight]
                let fat = measurement.values[.bodyFatPercentage]
                let lean = measurement.values[.leanBodyMass]
                let matching = bodies.filter { minute($0.date) == key }
                let body: BodyCompositionRecord
                let ownsBody: Bool
                if let existing = matching.first(where: {
                    compatible($0.weight, weight) && compatible($0.bodyFatPercentage, fat) && compatible($0.muscleMass, lean)
                }) {
                    body = existing
                    body.weight = body.weight ?? weight
                    body.bodyFatPercentage = body.bodyFatPercentage ?? fat
                    body.muscleMass = body.muscleMass ?? lean
                    ownsBody = false
                } else if !matching.isEmpty {
                    skippedCount += 1
                    continue
                } else {
                    body = BodyCompositionRecord(date: date, weight: weight, bodyFatPercentage: fat, muscleMass: lean)
                    context.insert(body)
                    bodies.append(body)
                    ownsBody = true
                }
                let willSync = syncToHealthKit && !writeInput(measurement).activeSampleKinds.isEmpty
                let detail = try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: measurement,
                    source: source, syncState: willSync ? .pending : .notRequested, ownsBodyRecord: ownsBody)
                context.insert(detail)
                inserted.append(detail)
                dates.insert(key)
            }
        }
        // The entire reviewed batch is committed before any HealthKit permission request.
        for detail in inserted where detail.syncState == .pending {
            guard let measurement = detail.measurement else { continue }
            do {
                let complete = try await BodyCompositionWriteService().saveImported(recordID: detail.id, input: writeInput(measurement))
                detail.syncState = complete ? .synced : .failed
                if !complete { syncFailedCount += 1 }
            } catch {
                detail.syncState = .failed
                syncFailedCount += 1
            }
            try context.save()
        }
        return InBodyImportResult(savedCount: inserted.count, skippedCount: skippedCount,
            syncFailedCount: syncFailedCount, latestRecordID: inserted.max(by: { $0.date < $1.date })?.id)
    }

    static func retry(_ record: InBodyMeasurementRecord, context: ModelContext) async throws {
        guard let measurement = record.measurement else { throw InBodyImportError.invalidMeasurement }
        guard !writeInput(measurement).activeSampleKinds.isEmpty else { throw BodyCompositionWriteError.emptyMeasurements }
        record.syncState = .pending
        try context.save()
        do {
            let complete = try await BodyCompositionWriteService().saveImported(recordID: record.id, input: writeInput(measurement))
            record.syncState = complete ? .synced : .failed
            if !complete { throw BodyCompositionWriteError.notAuthorized }
        } catch {
            record.syncState = .failed
            try context.save()
            throw error
        }
        try context.save()
    }

    @discardableResult
    static func delete(_ record: InBodyMeasurementRecord, context: ModelContext) async throws -> Bool {
        guard let measurement = record.measurement else { throw InBodyImportError.invalidMeasurement }
        let healthKitRemoved = record.syncState == .notRequested ? true : await BodyCompositionWriteService().deleteImported(recordID: record.id, input: writeInput(measurement))
        let id = record.bodyRecordID
        let bodies = try context.fetch(FetchDescriptor<BodyCompositionRecord>())
        // A pre-existing manual record can be linked. Retain it; remove only a body record
        // whose values exactly mirror the imported report and has no user memo.
        if record.ownsBodyRecord, let body = bodies.first(where: { $0.id == id }), body.memo.isEmpty,
           equivalent(body.weight, measurement.values[.weight]),
           equivalent(body.bodyFatPercentage, measurement.values[.bodyFatPercentage]),
           equivalent(body.muscleMass, measurement.values[.leanBodyMass]) {
            context.delete(body)
        }
        context.delete(record)
        try context.save()
        return healthKitRemoved
    }

    private static func minute(_ date: Date) -> Double {
        floor(date.timeIntervalSince1970 / 60)
    }

    private static func compatible(_ first: Double?, _ second: Double?) -> Bool {
        guard let first, let second else { return true }
        return abs(first - second) < 0.0001
    }

    private static func equivalent(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): abs(a - b) < 0.0001
        default: false
        }
    }

    private static func writeInput(_ measurement: InBodyMeasurement) -> BodyCompositionWriteInput {
        BodyCompositionWriteInput(date: measurement.date ?? Date(), weight: measurement.values[.weight],
                                  bodyFatPercentage: measurement.values[.bodyFatPercentage],
                                  leanBodyMass: measurement.values[.leanBodyMass],
                                  bodyMassIndex: measurement.values[.bodyMassIndex],
                                  height: measurement.values[.height])
    }
}
