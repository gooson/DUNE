#if os(iOS)
import Foundation
import HealthKit

/// Every exported quantity must also have a matching reader and unit.
/// Glucose is separate and can never be selected for export.
enum MealHealthField: String, CaseIterable, Sendable {
    case energy, carbohydrates, protein, fat, fiber, sugar, sodium, saturatedFat

    var type: HKQuantityType {
        switch self {
        case .energy: HKQuantityType(.dietaryEnergyConsumed)
        case .carbohydrates: HKQuantityType(.dietaryCarbohydrates)
        case .protein: HKQuantityType(.dietaryProtein)
        case .fat: HKQuantityType(.dietaryFatTotal)
        case .fiber: HKQuantityType(.dietaryFiber)
        case .sugar: HKQuantityType(.dietarySugar)
        case .sodium: HKQuantityType(.dietarySodium)
        case .saturatedFat: HKQuantityType(.dietaryFatSaturated)
        }
    }

    var unit: HKUnit {
        switch self {
        case .energy: .kilocalorie()
        case .sodium: .gramUnit(with: .milli)
        default: .gram()
        }
    }

    var path: WritableKeyPath<MealNutrients, Double?> {
        switch self {
        case .energy: \.energyKcal
        case .carbohydrates: \.carbohydratesG
        case .protein: \.proteinG
        case .fat: \.fatG
        case .fiber: \.fiberG
        case .sugar: \.sugarG
        case .sodium: \.sodiumMG
        case .saturatedFat: \.saturatedFatG
        }
    }
}

struct MealHealthService: Sendable {
    static let shared = MealHealthService()
    static let writeTypes = Set<HKSampleType>(MealHealthField.allCases.map(\.type))
    static let readTypes = Set<HKObjectType>(writeTypes)
    static let glucoseReadTypes: Set<HKObjectType> = [HKQuantityType(.bloodGlucose)]

    private var manager: HealthKitManager { .shared }

#if DEBUG
    private let fixture: MealHealthFixture?

    init(arguments: [String] = ProcessInfo.processInfo.arguments) {
        fixture = MealHealthFixture(arguments: arguments)
    }
#endif

    private func availableStore() async throws -> HKHealthStore {
        guard manager.isAvailable, !ProcessInfo.processInfo.arguments.contains("--uitesting") else {
            throw MealHealthError.unavailable
        }
        return await manager.healthStore
    }

    /// Only requested by an explicit action, independent of onboarding and workout access.
    func requestReadAccess() async throws {
#if DEBUG
        if fixture != nil { return }
#endif
        try await availableStore().requestAuthorization(toShare: [], read: Self.readTypes)
    }

    func requestGlucoseReadAccess() async throws {
#if DEBUG
        if fixture != nil { return }
#endif
        try await availableStore().requestAuthorization(toShare: [], read: Self.glucoseReadTypes)
    }

    func requestWriteAccess() async throws {
#if DEBUG
        if fixture != nil { return }
#endif
        try await availableStore().requestAuthorization(toShare: Self.writeTypes, read: [])
    }

    func sync(previous: MealRecord?, current: MealRecord?, version: Int64) async throws {
#if DEBUG
        if let fixture {
            try await MealHealthWriter.sync(previous: previous, current: current, version: version, store: fixture)
            return
        }
#endif
        let store = try await availableStore()
        try await MealHealthWriter.sync(previous: previous, current: current, version: version, store: store)
    }

    func nutrition(in interval: DateInterval, excludingMealIDs: Set<UUID>) async throws -> [MealHealthFood] {
        guard interval.duration > 0 else { return [] }
#if DEBUG
        if let fixture { return fixture.foods(at: interval.start) }
#endif
        _ = try await availableStore()
        let date = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictStartDate)
        async let foods = manager.execute(HKSampleQueryDescriptor(
            predicates: [.correlation(type: HKCorrelationType(.food), predicate: date)], sortDescriptors: []
        ))
        let samples = try await withThrowingTaskGroup(of: [HKQuantitySample].self) { group in
            for field in MealHealthField.allCases {
                group.addTask { [manager] in
                    let predicate = HKQuery.predicateForSamples(
                        withStart: interval.start, end: interval.end, options: .strictStartDate
                    )
                    return try await manager.execute(HKSampleQueryDescriptor(
                        predicates: [.quantitySample(type: field.type, predicate: predicate)], sortDescriptors: []
                    ))
                }
            }
            var result: [HKQuantitySample] = []
            for try await batch in group { result.append(contentsOf: batch) }
            return result
        }
        return try await Self.foods(
            correlations: foods, samples: samples, in: interval, excludingMealIDs: excludingMealIDs,
            ownBundle: HKSource.default().bundleIdentifier, source: Self.source
        )
    }

    /// Read correlation children first so that a second query returning the same UUID
    /// cannot double count it. Standalone samples keep their own identity and source.
    static func foods(
        correlations: [HKCorrelation], samples: [HKQuantitySample], in interval: DateInterval,
        excludingMealIDs: Set<UUID>, ownBundle: String, source: (HKSample) -> MealHealthSource
    ) -> [MealHealthFood] {
        var seen = Set<UUID>()
        var result: [MealHealthFood] = []
        func isLocal(_ origin: MealHealthSource) -> Bool {
            guard origin.bundleIdentifier == ownBundle,
                  let mealID = MealHealthWriter.mealID(from: origin.syncIdentifier) else { return false }
            return excludingMealIDs.contains(mealID)
        }
        func append(_ object: HKSample, children: [HKQuantitySample]) {
            guard interval.start <= object.startDate, object.startDate < interval.end else { return }
            let origin = source(object)
            let local = isLocal(origin)
            var values = MealNutrients()
            var sources: [MealHealthSource] = []
            for sample in children {
                guard interval.start <= sample.startDate, sample.startDate < interval.end,
                      seen.insert(sample.uuid).inserted, !local,
                      let field = MealHealthField.allCases.first(where: { $0.type == sample.quantityType }),
                      sample.quantity.is(compatibleWith: field.unit) else { continue }
                let member = source(sample)
                guard !isLocal(member) else { continue }
                let value = sample.quantity.doubleValue(for: field.unit)
                let sum = (values[keyPath: field.path] ?? 0) + value
                guard value >= 0, sum.isFinite else { continue }
                var candidate = values
                candidate[keyPath: field.path] = sum
                guard candidate.isValid else { continue }
                values = candidate
                sources.append(member)
            }
            guard !sources.isEmpty else { return }
            result.append(MealHealthFood(
                id: object.uuid, name: object.metadata?[HKMetadataKeyFoodType] as? String,
                date: object.startDate, nutrients: values, source: origin, samples: sources
            ))
        }
        for food in correlations {
            append(food, children: food.objects.compactMap { $0 as? HKQuantitySample })
        }
        for sample in samples where !seen.contains(sample.uuid) { append(sample, children: [sample]) }
        return result.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }

    func glucose(in interval: DateInterval) async throws -> [MealGlucoseReading] {
        guard interval.duration > 0 else { return [] }
#if DEBUG
        if fixture != nil { return [] }
#endif
        let store = try await availableStore()
        let type = HKQuantityType(.bloodGlucose)
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictStartDate)
        let samples = try await manager.execute(HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)], sortDescriptors: []
        ))
        guard !samples.isEmpty else { return [] }
        guard let unit = try await store.preferredUnits(for: [type])[type] else {
            throw MealHealthError.unsupportedUnit
        }
        return try Self.readings(samples, in: interval, unit: unit, source: Self.source)
    }

    /// Return only original measurements. No interpolation, gap filling or source merging.
    static func readings(
        _ samples: [HKQuantitySample], in interval: DateInterval, unit: HKUnit,
        source: (HKSample) -> MealHealthSource
    ) throws -> [MealGlucoseReading] {
        let label: String
        if unit == HKUnit(from: "mg/dL") {
            label = "mg/dL"
        } else if unit == HKUnit.moleUnit(with: .milli, molarMass: HKUnitMolarMassBloodGlucose).unitDivided(by: .liter()) {
            label = "mmol/L"
        } else {
            throw MealHealthError.unsupportedUnit
        }
        return samples.compactMap { sample -> MealGlucoseReading? in
            guard sample.quantityType == HKQuantityType(.bloodGlucose),
                  interval.start <= sample.startDate, sample.startDate < interval.end,
                  sample.quantity.is(compatibleWith: unit) else { return nil }
            let value = sample.quantity.doubleValue(for: unit)
            guard value.isFinite, value > 0 else { return nil }
            return MealGlucoseReading(
                id: sample.uuid, date: sample.startDate, value: value, unit: label, source: source(sample)
            )
        }.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }

    private static func source(_ sample: HKSample) -> MealHealthSource {
        let revision = sample.sourceRevision
        let os = revision.operatingSystemVersion
        return MealHealthSource(
            id: sample.uuid, name: revision.source.name, bundleIdentifier: revision.source.bundleIdentifier,
            version: revision.version, device: sample.device?.name ?? sample.device?.model,
            syncIdentifier: sample.metadata?[HKMetadataKeySyncIdentifier] as? String,
            syncVersion: (sample.metadata?[HKMetadataKeySyncVersion] as? NSNumber)?.int64Value,
            productType: revision.productType,
            operatingSystem: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            deviceIdentifier: sample.device?.localIdentifier
        )
    }
}

#if DEBUG
/// The UI fixture exercises the production export planner with a local sink.
/// A fixture-only flag must never override normal authorization in a debug app.
struct MealHealthFixture: MealHealthWriting {
    private let fail: Bool

    init?(arguments: [String]) {
        guard arguments.contains("--uitesting"), arguments.contains("--ui-test-meal-health") else { return nil }
        fail = arguments.contains("--ui-test-meal-health-fail")
    }

    func foods(at date: Date) -> [MealHealthFood] {
        let examples = [
            ("10000000-0000-4000-8000-000000000001", "Fixture Kitchen", "fixture.kitchen"),
            ("10000000-0000-4000-8000-000000000002", "Fixture Diary", "fixture.diary")
        ]
        return examples.compactMap { identifier, name, bundle in
            guard let id = UUID(uuidString: identifier) else { return nil }
            let source = MealHealthSource(id: id, name: name, bundleIdentifier: bundle)
            return MealHealthFood(
                id: id, name: "Fixture Oats", date: date,
                nutrients: MealNutrients(energyKcal: 180, carbohydratesG: 30, proteinG: 6, fatG: 4),
                source: source, samples: [source]
            )
        }
    }

    func allows(_ field: MealHealthField) -> Bool { true }

    func saveFoods(_ foods: [HKCorrelation]) async throws {
        if fail { throw MealHealthError.unavailable }
    }

    func deleteOwned(_ type: HKSampleType, syncIDs: [String], before version: Int64) async throws {
        if fail { throw MealHealthError.unavailable }
    }
}
#endif
#endif
