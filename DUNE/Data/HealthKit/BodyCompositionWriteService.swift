import Foundation
import HealthKit

enum BodyCompositionSampleKind: String, CaseIterable, Sendable {
    case weight
    case bodyFatPercentage = "body-fat-percentage"
    case leanBodyMass = "lean-body-mass"
    case bodyMassIndex = "body-mass-index"
    case height

    var quantityType: HKQuantityType {
        switch self {
        case .weight:
            HKQuantityType(.bodyMass)
        case .bodyFatPercentage:
            HKQuantityType(.bodyFatPercentage)
        case .leanBodyMass:
            HKQuantityType(.leanBodyMass)
        case .bodyMassIndex:
            HKQuantityType(.bodyMassIndex)
        case .height:
            HKQuantityType(.height)
        }
    }
}

struct BodyCompositionWriteInput: Sendable {
    static let syncIdentifierPrefix = "com.dune.body-composition"

    let date: Date
    let weight: Double?
    let bodyFatPercentage: Double?
    let leanBodyMass: Double?
    let bodyMassIndex: Double?
    let height: Double?

    init(
        date: Date,
        weight: Double?,
        bodyFatPercentage: Double?,
        leanBodyMass: Double?,
        bodyMassIndex: Double? = nil,
        height: Double? = nil
    ) {
        self.date = date
        self.weight = weight
        self.bodyFatPercentage = bodyFatPercentage
        self.leanBodyMass = leanBodyMass
        self.bodyMassIndex = bodyMassIndex
        self.height = height
    }

#if os(iOS)
    init(record: BodyCompositionRecord) {
        self.init(
            date: record.date,
            weight: record.weight,
            bodyFatPercentage: record.bodyFatPercentage,
            leanBodyMass: record.muscleMass
        )
    }
#endif

    var activeSampleKinds: Set<BodyCompositionSampleKind> {
        Set(BodyCompositionSampleKind.allCases.filter { quantity(for: $0) != nil })
    }

    func makeSamples(
        recordID: UUID,
        syncVersion: Int64 = Self.makeSyncVersion()
    ) -> [HKQuantitySample] {
        BodyCompositionSampleKind.allCases.compactMap { kind in
            guard let quantity = quantity(for: kind) else { return nil }
            return HKQuantitySample(
                type: kind.quantityType,
                quantity: quantity,
                start: date,
                end: date,
                metadata: [
                    HKMetadataKeySyncIdentifier: Self.syncIdentifier(recordID: recordID, kind: kind),
                    HKMetadataKeySyncVersion: NSNumber(value: syncVersion),
                    HKMetadataKeyExternalUUID: recordID.uuidString.lowercased(),
                ]
            )
        }
    }

    static func syncIdentifier(recordID: UUID, kind: BodyCompositionSampleKind) -> String {
        "\(syncIdentifierPrefix).\(recordID.uuidString.lowercased()).\(kind.rawValue)"
    }

    static func makeSyncVersion(now: Date = Date()) -> Int64 {
        Int64(now.timeIntervalSince1970 * 1_000_000)
    }

    private func quantity(for kind: BodyCompositionSampleKind) -> HKQuantity? {
        switch kind {
        case .weight:
            guard let weight, weight > 0, weight.isFinite else { return nil }
            return HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: weight)
        case .bodyFatPercentage:
            guard let bodyFatPercentage,
                  bodyFatPercentage >= 0, bodyFatPercentage <= 100,
                  bodyFatPercentage.isFinite else { return nil }
            return HKQuantity(unit: .percent(), doubleValue: bodyFatPercentage / 100)
        case .leanBodyMass:
            guard let leanBodyMass, leanBodyMass > 0, leanBodyMass.isFinite else { return nil }
            return HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: leanBodyMass)
        case .bodyMassIndex:
            guard let bodyMassIndex, bodyMassIndex > 0, bodyMassIndex.isFinite else { return nil }
            return HKQuantity(unit: .count(), doubleValue: bodyMassIndex)
        case .height:
            guard let height, height > 0, height.isFinite else { return nil }
            return HKQuantity(unit: .meter(), doubleValue: height / 100)
        }
    }
}

protocol BodyCompositionWriting: Sendable {
    func save(recordID: UUID, input: BodyCompositionWriteInput) async throws
    func update(recordID: UUID, previousInput: BodyCompositionWriteInput, input: BodyCompositionWriteInput) async throws
    func delete(recordID: UUID, input: BodyCompositionWriteInput) async throws
}

enum BodyCompositionWriteError: Error {
    case emptyMeasurements
    case notAuthorized
    case saveFailed
    case deleteFailed
}

struct BodyCompositionWriteService: BodyCompositionWriting, Sendable {
    private let manager: HealthKitManager
    private static let shouldBypassHealthKitSyncForAutomatedUITests =
        ProcessInfo.processInfo.arguments.contains("--uitesting")

    init(manager: HealthKitManager = .shared) {
        self.manager = manager
    }

    func save(recordID: UUID, input: BodyCompositionWriteInput) async throws {
        try await sync(recordID: recordID, previousInput: nil, currentInput: input)
    }

    /// A result sheet may already have been synced by another device or app.
    /// Match equal values inside the same measurement minute when they are readable.
    /// The imported record owns only samples written with its own sync identifiers.
    func saveImported(recordID: UUID, input: BodyCompositionWriteInput,
                      previousInput: BodyCompositionWriteInput? = nil) async throws -> Bool {
        let kinds = input.activeSampleKinds
        guard !kinds.isEmpty else { throw BodyCompositionWriteError.emptyMeasurements }
        if Self.shouldBypassHealthKitSyncForAutomatedUITests { return true }
        let requiredKinds = kinds.union(previousInput?.activeSampleKinds ?? [])
        try await manager.requestBodyCompositionWriteAuthorization(for: Set(requiredKinds.map(\.quantityType)))
        let store = await manager.healthStore
        let proposed = input.makeSamples(recordID: recordID)
        let allowed = Set(requiredKinds.filter { store.authorizationStatus(for: $0.quantityType) == .sharingAuthorized })
        let minute = Date(timeIntervalSince1970: floor(input.date.timeIntervalSince1970 / 60) * 60)
        let minutePredicate = HKQuery.predicateForSamples(withStart: minute, end: minute.addingTimeInterval(60), options: .strictStartDate)
        var newSamples: [HKQuantitySample] = []
        var removedKinds = allowed.subtracting(kinds)
        for kind in BodyCompositionSampleKind.allCases where allowed.contains(kind) && kinds.contains(kind) {
            guard let sample = proposed.first(where: { $0.quantityType == kind.quantityType }) else { continue }
            try Task.checkCancellation()
            // Also read this report's own previous sample, which may have a
            // different timestamp after an explicit CSV correction.
            let ownPredicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier,
                allowedValues: [BodyCompositionWriteInput.syncIdentifier(recordID: recordID, kind: kind)])
            let predicate = NSCompoundPredicate(orPredicateWithSubpredicates: [minutePredicate, ownPredicate])
            let query = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: sample.quantityType, predicate: predicate)],
                sortDescriptors: [], limit: HKObjectQueryNoLimit
            )
            // HealthKit does not disclose read denial. A matching readable sample can be reused.
            let existing = try await manager.execute(query)
            switch Self.importedDecision(proposed: sample, existing: existing) {
            case .save: newSamples.append(sample)
            case .reuse: break
            case .removeStaleOwned: removedKinds.insert(kind)
            }
        }
        if !newSamples.isEmpty { try await store.save(newSamples) }
        if !removedKinds.isEmpty {
            try await deleteSamples(recordID: recordID, kinds: removedKinds, store: store)
        }
        return allowed == requiredKinds
    }

    enum ImportedDecision: Equatable { case save, reuse, removeStaleOwned }

    /// Only a matching identifier identifies an app-owned sample. An external
    /// measurement is reusable when its quantity and measurement minute agree.
    static func importedDecision(proposed: HKQuantitySample, existing: [HKQuantitySample]) -> ImportedDecision {
        let identifier = proposed.metadata?[HKMetadataKeySyncIdentifier] as? String
        let owned = existing.filter { sample in
            identifier != nil && sample.metadata?[HKMetadataKeySyncIdentifier] as? String == identifier
        }
        if owned.contains(where: { $0.startDate == proposed.startDate && $0.quantity.compare(proposed.quantity) == .orderedSame }) {
            return .reuse
        }
        let minute = floor(proposed.startDate.timeIntervalSince1970 / 60)
        let externalMatch = existing.contains { sample in
            (identifier == nil || sample.metadata?[HKMetadataKeySyncIdentifier] as? String != identifier)
                && floor(sample.startDate.timeIntervalSince1970 / 60) == minute
                && sample.quantity.compare(proposed.quantity) == .orderedSame
        }
        if externalMatch { return owned.isEmpty ? .reuse : .removeStaleOwned }
        return .save
    }

    func update(recordID: UUID, previousInput: BodyCompositionWriteInput, input: BodyCompositionWriteInput) async throws {
        try await sync(recordID: recordID, previousInput: previousInput, currentInput: input)
    }

    func delete(recordID: UUID, input: BodyCompositionWriteInput) async throws {
        try await sync(recordID: recordID, previousInput: input, currentInput: nil)
    }

    /// Imported records remain removable from DUNE even when HealthKit permission changes.
    /// Only samples with this report's own identifier are eligible for cleanup.
    func deleteImported(recordID: UUID, input: BodyCompositionWriteInput) async -> Bool {
        let kinds = input.activeSampleKinds
        if kinds.isEmpty || Self.shouldBypassHealthKitSyncForAutomatedUITests { return true }
        do {
            try await manager.requestBodyCompositionWriteAuthorization(for: Set(kinds.map(\.quantityType)))
            let store = await manager.healthStore
            let allowed = Set(kinds.filter { store.authorizationStatus(for: $0.quantityType) == .sharingAuthorized })
            try await deleteSamples(recordID: recordID, kinds: allowed, store: store)
            return allowed == kinds
        } catch {
            AppLogger.healthKit.error("Imported body measurement cleanup did not complete")
            return false
        }
    }

    private func sync(
        recordID: UUID,
        previousInput: BodyCompositionWriteInput?,
        currentInput: BodyCompositionWriteInput?
    ) async throws {
        let previousKinds = previousInput?.activeSampleKinds ?? []
        let currentKinds = currentInput?.activeSampleKinds ?? []
        guard !previousKinds.isEmpty || !currentKinds.isEmpty else {
            throw BodyCompositionWriteError.emptyMeasurements
        }

        // Automated UI tests verify local form flows and should not depend on
        // simulator HealthKit authorization or write availability.
        if Self.shouldBypassHealthKitSyncForAutomatedUITests {
            AppLogger.healthKit.info("Skipping body composition HealthKit sync for automated UI tests")
            return
        }

        let requiredTypes = Set(previousKinds.union(currentKinds).map(\.quantityType))
        try await manager.requestBodyCompositionWriteAuthorization(for: requiredTypes)

        let store = await manager.healthStore
        let isAuthorized = requiredTypes.allSatisfy { type in
            store.authorizationStatus(for: type) == .sharingAuthorized
        }
        guard isAuthorized else {
            throw BodyCompositionWriteError.notAuthorized
        }

        if let currentInput {
            let samples = currentInput.makeSamples(recordID: recordID)
            if !samples.isEmpty {
                do {
                    try await store.save(samples)
                } catch {
                    AppLogger.healthKit.error("Saving body composition samples failed: \(error.localizedDescription)")
                    throw BodyCompositionWriteError.saveFailed
                }
            }
        }

        let removedKinds = previousKinds.subtracting(currentKinds)
        if !removedKinds.isEmpty {
            do {
                try await deleteSamples(recordID: recordID, kinds: removedKinds, store: store)
            } catch {
                AppLogger.healthKit.error("Deleting body composition samples failed: \(error.localizedDescription)")
                throw BodyCompositionWriteError.deleteFailed
            }
        }

        AppLogger.healthKit.info("Synced body composition samples to HealthKit")
    }

    private func deleteSamples(
        recordID: UUID,
        kinds: Set<BodyCompositionSampleKind>,
        store: HKHealthStore
    ) async throws {
        for kind in kinds {
            let predicate = HKQuery.predicateForObjects(
                withMetadataKey: HKMetadataKeySyncIdentifier,
                allowedValues: [BodyCompositionWriteInput.syncIdentifier(recordID: recordID, kind: kind)]
            )
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                store.deleteObjects(of: kind.quantityType, predicate: predicate) { success, _, error in
                    if let error {
                        continuation.resume(throwing: error)
                        return
                    }
                    guard success else {
                        continuation.resume(throwing: BodyCompositionWriteError.deleteFailed)
                        return
                    }
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
