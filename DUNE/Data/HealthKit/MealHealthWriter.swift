#if os(iOS)
import Foundation
import HealthKit

protocol MealHealthWriting: Sendable {
    func allows(_ field: MealHealthField) -> Bool
    func saveFoods(_ foods: [HKCorrelation]) async throws
    func deleteOwned(_ type: HKSampleType, syncIDs: [String], before version: Int64) async throws
}

extension HKHealthStore: MealHealthWriting {
    func allows(_ field: MealHealthField) -> Bool {
        authorizationStatus(for: field.type) == .sharingAuthorized
    }

    func saveFoods(_ foods: [HKCorrelation]) async throws {
        try await save(foods)
    }

    func deleteOwned(_ type: HKSampleType, syncIDs: [String], before version: Int64) async throws {
        guard !syncIDs.isEmpty else { return }
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: syncIDs),
            HKQuery.predicateForObjects(
                withMetadataKey: HKMetadataKeySyncVersion, operatorType: .lessThan, value: NSNumber(value: version)
            )
        ])
        _ = try await deleteObjects(of: type, predicate: predicate)
    }
}

enum MealHealthWriter {
    private static let prefix = "com.dune.meal.v1."

    static func mealID(from identifier: String?) -> UUID? {
        guard let identifier, identifier.hasPrefix(prefix) else { return nil }
        let parts = identifier.dropFirst(prefix.count).split(separator: ".")
        guard (2...3).contains(parts.count), UUID(uuidString: String(parts[1])) != nil,
              parts.count == 2 || MealHealthField(rawValue: String(parts[2])) != nil else { return nil }
        return UUID(uuidString: String(parts[0]))
    }

    /// The local ledger serializes changes and retains each revision until both
    /// replacement and cleanup succeed. A retry can add newly authorized fields
    /// to the same food, so the complete correlation must outrank a partial one.
    static func sync(
        previous: MealRecord?, current: MealRecord?, version: Int64, store: any MealHealthWriting
    ) async throws {
        // Reserve ranks inside each persisted revision independently of which
        // nutrient types a later app release supports.
        let stride: Int64 = 256
        guard let meal = current ?? previous, version > 0, version < Int64.max / stride,
              previous.map({ $0.id == meal.id && $0.importedHealthID == nil }) ?? true,
              current.map({ $0.isValid && $0.importedHealthID == nil }) ?? true else {
            throw MealHealthError.invalidRecord
        }

        let allowed = Set(MealHealthField.allCases.filter(store.allows))
        let baseVersion = version * stride
        let mealPrefix = prefix + meal.id.uuidString + "."
        var foods: [HKCorrelation] = []
        var needed = Set<MealHealthField>()
        var kept = Set<String>()
        for item in current?.items ?? [] where !item.isEstimated {
            let values = item.consumedNutrients
            let foodID = mealPrefix + item.id.uuidString
            let fields = MealHealthField.allCases.filter { values[keyPath: $0.path] != nil }
            guard !fields.isEmpty else { continue }
            needed.formUnion(fields)
            kept.insert(foodID)
            kept.formUnion(fields.map { foodID + "." + $0.rawValue })
            let permitted = fields.filter(allowed.contains)
            let syncVersion = baseVersion + Int64(permitted.count)
            var children = Set<HKSample>()
            for field in permitted {
                guard let value = values[keyPath: field.path] else { continue }
                let syncID = foodID + "." + field.rawValue
                children.insert(HKQuantitySample(
                    type: field.type, quantity: HKQuantity(unit: field.unit, doubleValue: value),
                    start: meal.consumedAt, end: meal.consumedAt,
                    metadata: metadata(name: item.name, syncID: syncID, version: syncVersion)
                ))
            }
            if !children.isEmpty {
                foods.append(HKCorrelation(
                    type: HKCorrelationType(.food), start: meal.consumedAt, end: meal.consumedAt,
                    objects: children,
                    metadata: metadata(name: item.name, syncID: foodID, version: syncVersion)
                ))
            }
        }
        if kept.isEmpty, previous == nil {
            throw MealHealthError.invalidRecord
        }

        // A pending edit can supersede several partial writes. The previous
        // snapshot retains item IDs, but its nutrients may predate those writes.
        let itemIDs = Set((previous?.items ?? []).map(\.id)).union((current?.items ?? []).map(\.id))
        let foodIDs = itemIDs.map { mealPrefix + $0.uuidString }
        let removedFoods = foodIDs.filter { !kept.contains($0) }
        for item in previous?.items ?? [] where !item.isEstimated {
            let values = item.consumedNutrients
            for field in MealHealthField.allCases where values[keyPath: field.path] != nil {
                needed.insert(field)
            }
        }

        try Task.checkCancellation()
        if !foods.isEmpty { try await store.saveFoods(foods) }
        // Do not remove a whole correlation when a child still needs permission.
        if !removedFoods.isEmpty, needed.isSubset(of: allowed) {
            try await store.deleteOwned(HKCorrelationType(.food), syncIDs: removedFoods, before: baseVersion)
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for field in allowed {
                let ids = foodIDs.map { $0 + "." + field.rawValue }.filter { !kept.contains($0) }
                guard !ids.isEmpty else { continue }
                group.addTask {
                    try await store.deleteOwned(field.type, syncIDs: ids, before: baseVersion)
                }
            }
            try await group.waitForAll()
        }
        guard needed.isSubset(of: allowed) else { throw MealHealthError.partialAuthorization }
    }

    private static func metadata(name: String, syncID: String, version: Int64) -> [String: Any] {
        [
            HKMetadataKeyFoodType: name,
            HKMetadataKeySyncIdentifier: syncID,
            HKMetadataKeySyncVersion: NSNumber(value: version)
        ]
    }
}
#endif
