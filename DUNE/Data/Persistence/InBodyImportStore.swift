import Foundation
import SwiftData

struct InBodyImportResult: Sendable {
    let savedCount: Int
    let updatedCount: Int
    let overwrittenCount: Int
    let skippedCount: Int
    let syncFailedCount: Int
    let latestRecordID: UUID?

    init(savedCount: Int, updatedCount: Int = 0, overwrittenCount: Int = 0, skippedCount: Int, syncFailedCount: Int, latestRecordID: UUID?) {
        self.savedCount = savedCount
        self.updatedCount = updatedCount
        self.overwrittenCount = overwrittenCount
        self.skippedCount = skippedCount
        self.syncFailedCount = syncFailedCount
        self.latestRecordID = latestRecordID
    }
}

@MainActor
enum InBodyImportStore {
    enum ReviewStatus { case newRecord, supplement, alreadySaved, conflict }

    /// Review and persistence share this gate; a date alone never identifies a report.
    static func reviewStatus(for measurement: InBodyMeasurement, records: [InBodyMeasurementRecord], bodies: [BodyCompositionRecord]) -> ReviewStatus {
        guard let date = measurement.date else { return .conflict }
        let matching = records.filter { minute($0.date) == minute(date) }
        guard !matching.isEmpty else { return .newRecord }
        guard matching.count == 1, let detail = matching.first,
              bodies.filter({ $0.id == detail.bodyRecordID }).count == 1,
              let existing = detail.measurement, canMatch(existing, measurement) else { return .conflict }
        return supplemented(existing, with: measurement) == existing ? .alreadySaved : .supplement
    }

    static func reviewStatus(for measurement: InBodyMeasurement, records: [InBodyMeasurementRecord], context: ModelContext) -> ReviewStatus {
        guard let date = measurement.date else { return .conflict }
        let matching = records.filter { minute($0.date) == minute(date) }
        guard !matching.isEmpty else { return .newRecord }
        guard matching.count == 1, let detail = matching.first else { return .conflict }
        let linkedID = detail.bodyRecordID
        let descriptor = FetchDescriptor<BodyCompositionRecord>(predicate: #Predicate { $0.id == linkedID })
        guard let bodies = try? context.fetch(descriptor) else { return .conflict }
        return reviewStatus(for: measurement, records: matching, bodies: bodies)
    }

    private static func canMatch(_ existing: InBodyMeasurement, _ incoming: InBodyMeasurement) -> Bool {
        guard existing.isValid(), incoming.isValid(), !existing.isHistorical, !incoming.isHistorical,
              let existingDate = existing.date, let incomingDate = incoming.date,
              minute(existingDate) == minute(incomingDate) else { return false }
        let identifying: Set<InBodyMetric> = [.weight, .bodyFatPercentage, .leanBodyMass, .skeletalMuscleMass]
        let savedIdentifiers = identifying.intersection(existing.values.keys)
        let incomingIdentifiers = identifying.intersection(incoming.values.keys)
        let sharedCount = savedIdentifiers.intersection(incomingIdentifiers).count
        // Sparse legacy reports are eligible only when both reports identify
        // the same pair. Extra, unverifiable identifying values need stronger
        // evidence (at least three matching measurements).
        guard sharedCount >= 3 || (sharedCount == 2 && savedIdentifiers == incomingIdentifiers),
              existing.values.allSatisfy({ compatible($0.value, incoming.values[$0.key]) }),
              existing.sex == nil || incoming.sex == nil || existing.sex == incoming.sex,
              existing.deviceModel == nil || incoming.deviceModel == nil || existing.deviceModel == incoming.deviceModel
        else { return false }
        return true
    }

    private static func supplemented(_ existing: InBodyMeasurement, with incoming: InBodyMeasurement) -> InBodyMeasurement {
        var result = existing
        result.bmiGrade = existing.bmiGrade ?? incoming.bmiGrade
        result.bodyFatGrade = existing.bodyFatGrade ?? incoming.bodyFatGrade
        for region in InBodyRegion.allCases {
            result.muscleGrades[region] = existing.muscleGrades[region] ?? incoming.muscleGrades[region]
            result.fatGrades[region] = existing.fatGrades[region] ?? incoming.fatGrades[region]
        }
        return result
    }

    static func save(measurements: [InBodyMeasurement], source: InBodyImportSource,
                     syncToHealthKit: Bool, context: ModelContext) async throws -> InBodyImportResult {
        guard !measurements.isEmpty, measurements.allSatisfy({ $0.isValid() }) else {
            throw InBodyImportError.invalidMeasurement
        }
        if source == .csv {
            return try await saveCSV(measurements: measurements, syncToHealthKit: syncToHealthKit, context: context)
        }
        var skippedCount = 0
        var syncFailedCount = 0
        var inserted: [InBodyMeasurementRecord] = []
        var updated: [InBodyMeasurementRecord] = []
        var records = try context.fetch(FetchDescriptor<InBodyMeasurementRecord>())
        var bodies = try context.fetch(FetchDescriptor<BodyCompositionRecord>())
        try context.transaction {
            for measurement in measurements {
                guard let date = measurement.date else { throw InBodyImportError.invalidMeasurement }
                let key = minute(date)
                let matchingDetails = records.filter { minute($0.date) == key }
                if !matchingDetails.isEmpty {
                    guard reviewStatus(for: measurement, records: records, bodies: bodies) == .supplement,
                          let detail = matchingDetails.first, let existing = detail.measurement else {
                        skippedCount += 1
                        continue
                    }
                    // Only the payload grades change. Identity, measurements, ownership and
                    // HealthKit state remain untouched, including a pending/failed sync.
                    detail.payload = try JSONEncoder().encode(supplemented(existing, with: measurement))
                    if !inserted.contains(where: { $0.id == detail.id }),
                       !updated.contains(where: { $0.id == detail.id }) { updated.append(detail) }
                    continue
                }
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
                records.append(detail)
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
        return InBodyImportResult(savedCount: inserted.count, updatedCount: updated.count, skippedCount: skippedCount,
            syncFailedCount: syncFailedCount, latestRecordID: (inserted + updated).max(by: { $0.date < $1.date })?.id)
    }

    enum CSVTarget {
        case newRecord, replace(InBodyMeasurementRecord), conflict
    }

    /// Exact measurement minutes take precedence. A unique existing result on
    /// a day with one selected CSV result can also be corrected (including its time).
    static func csvTargets(for measurements: [InBodyMeasurement], records: [InBodyMeasurementRecord],
                           calendar: Calendar = .current) -> [CSVTarget] {
        let incomingDays = Dictionary(grouping: measurements.compactMap(\.date), by: { calendar.startOfDay(for: $0) })
        let savedDays = Dictionary(grouping: records, by: { calendar.startOfDay(for: $0.date) })
        return measurements.map { measurement in
            guard let date = measurement.date else { return .conflict }
            let day = calendar.startOfDay(for: date)
            let saved = savedDays[day] ?? []
            let exact = saved.filter { minute($0.date) == minute(date) }
            if exact.count == 1, let record = exact.first { return .replace(record) }
            if exact.count > 1 { return .conflict }
            if incomingDays[day]?.count == 1, saved.count == 1, let record = saved.first { return .replace(record) }
            if incomingDays[day]?.count == 1, saved.count > 1 { return .conflict }
            return .newRecord
        }
    }

    private static func csvReplacement(_ previous: InBodyMeasurement, incoming: InBodyMeasurement) -> InBodyMeasurement {
        var result = previous
        result.date = incoming.date
        result.isHistorical = false
        result.values.merge(incoming.values) { _, new in new }
        result.deviceModel = incoming.deviceModel ?? previous.deviceModel
        if let values = incoming.csvValues { result.csvValues = (previous.csvValues ?? [:]).merging(values) { _, new in new } }
        if let values = incoming.regionalMuscleMass { result.regionalMuscleMass = (previous.regionalMuscleMass ?? [:]).merging(values) { _, new in new } }
        if let values = incoming.regionalFatMass { result.regionalFatMass = (previous.regionalFatMass ?? [:]).merging(values) { _, new in new } }
        if let values = incoming.regionalWaterRatio { result.regionalWaterRatio = (previous.regionalWaterRatio ?? [:]).merging(values) { _, new in new } }
        return result
    }

    private static func saveCSV(measurements: [InBodyMeasurement], syncToHealthKit: Bool,
                                context: ModelContext) async throws -> InBodyImportResult {
        let records = try context.fetch(FetchDescriptor<InBodyMeasurementRecord>())
        var bodies = try context.fetch(FetchDescriptor<BodyCompositionRecord>())
        let targets = csvTargets(for: measurements, records: records)
        var inserted: [InBodyMeasurementRecord] = [], overwritten: [InBodyMeasurementRecord] = []
        var sync: [(record: InBodyMeasurementRecord, previous: BodyCompositionWriteInput?)] = []
        var skipped = 0, syncFailed = 0
        var processedMinutes = Set<Double>()
        try context.transaction {
            for (measurement, target) in zip(measurements, targets) {
                guard let date = measurement.date, processedMinutes.insert(minute(date)).inserted else { skipped += 1; continue }
                let body: BodyCompositionRecord
                switch target {
                case .conflict:
                    skipped += 1
                case .replace(let detail):
                    let linked = bodies.filter { $0.id == detail.bodyRecordID }
                    guard linked.count == 1, let existingBody = linked.first,
                          records.filter({ $0.bodyRecordID == detail.bodyRecordID }).count == 1,
                          !bodies.contains(where: { $0.id != detail.bodyRecordID && minute($0.date) == minute(date) }),
                          let previous = detail.measurement else { skipped += 1; continue }
                    let replacement = csvReplacement(previous, incoming: measurement)
                    guard replacement.isValid() else { skipped += 1; continue }
                    let changed = replacement != previous || detail.source != .csv
                    if changed {
                        let previousSync = detail.syncState
                        existingBody.date = date
                        existingBody.weight = replacement[.weight] ?? existingBody.weight
                        existingBody.bodyFatPercentage = replacement[.bodyFatPercentage] ?? existingBody.bodyFatPercentage
                        existingBody.muscleMass = replacement[.leanBodyMass] ?? existingBody.muscleMass
                        detail.date = date
                        detail.payload = try JSONEncoder().encode(replacement)
                        detail.source = .csv
                        let supported: [InBodyMetric] = [.weight, .bodyFatPercentage, .leanBodyMass, .bodyMassIndex, .height]
                        let healthChanged = previous.date != replacement.date || supported.contains { previous[$0] != replacement[$0] }
                        if healthChanged && previousSync != .notRequested { detail.syncState = .pending }
                        if syncToHealthKit && (healthChanged || previousSync != .synced), !writeInput(replacement).activeSampleKinds.isEmpty {
                            detail.syncState = .pending
                            sync.append((detail, previousSync == .notRequested ? nil : writeInput(previous)))
                        }
                        overwritten.append(detail)
                    } else if syncToHealthKit && detail.syncState != .synced, !writeInput(replacement).activeSampleKinds.isEmpty {
                        detail.syncState = .pending
                        sync.append((detail, nil))
                        overwritten.append(detail)
                    } else { skipped += 1 }
                case .newRecord:
                    let matching = bodies.filter { minute($0.date) == minute(date) }
                    if matching.count > 1 { skipped += 1; continue }
                    if let existing = matching.first {
                        // Link an existing manual entry at this exact time. Its memo survives.
                        guard !records.contains(where: { $0.bodyRecordID == existing.id }) else { skipped += 1; continue }
                        body = existing
                        body.date = date
                        body.weight = measurement[.weight] ?? body.weight
                        body.bodyFatPercentage = measurement[.bodyFatPercentage] ?? body.bodyFatPercentage
                        body.muscleMass = measurement[.leanBodyMass] ?? body.muscleMass
                    } else {
                        body = BodyCompositionRecord(date: date, weight: measurement[.weight],
                            bodyFatPercentage: measurement[.bodyFatPercentage], muscleMass: measurement[.leanBodyMass])
                        context.insert(body)
                        bodies.append(body)
                    }
                    let willSync = syncToHealthKit && !writeInput(measurement).activeSampleKinds.isEmpty
                    let detail = try InBodyMeasurementRecord(bodyRecordID: body.id, measurement: measurement,
                        source: .csv, syncState: willSync ? .pending : .notRequested, ownsBodyRecord: matching.isEmpty)
                    context.insert(detail)
                    inserted.append(detail)
                    if willSync { sync.append((detail, nil)) }
                }
            }
        }
        for job in sync {
            guard let measurement = job.record.measurement else { continue }
            do {
                let service = BodyCompositionWriteService()
                let input = writeInput(measurement)
                if let previous = job.previous {
                    try await service.update(recordID: job.record.id, previousInput: previous, input: input)
                    job.record.syncState = .synced
                } else {
                    job.record.syncState = try await service.saveImported(recordID: job.record.id, input: input) ? .synced : .failed
                }
            } catch { job.record.syncState = .failed }
            if job.record.syncState == .failed { syncFailed += 1 }
            try context.save()
        }
        return InBodyImportResult(savedCount: inserted.count, overwrittenCount: overwritten.count,
            skippedCount: skipped, syncFailedCount: syncFailed, latestRecordID: (inserted + overwritten).max(by: { $0.date < $1.date })?.id)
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
