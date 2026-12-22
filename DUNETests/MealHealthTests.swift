import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("Meal nutrition and glucose in Health")
struct MealHealthTests {
    private let date = Date(timeIntervalSince1970: 1_700_000_000)
    private var day: DateInterval { DateInterval(start: date, duration: 86_400) }

    private actor Store: MealHealthWriting {
        let allowed: Set<MealHealthField>
        private(set) var foods: [HKCorrelation] = []
        private(set) var removed: [String: Set<String>] = [:]
        private var shouldFail: Bool

        init(_ allowed: Set<MealHealthField> = Set(MealHealthField.allCases), failOnce: Bool = false) {
            self.allowed = allowed
            shouldFail = failOnce
        }

        nonisolated func allows(_ field: MealHealthField) -> Bool { allowed.contains(field) }

        func saveFoods(_ foods: [HKCorrelation]) async throws {
            if shouldFail {
                shouldFail = false
                throw MealHealthError.unavailable
            }
            self.foods = foods
        }

        func deleteOwned(_ type: HKSampleType, syncIDs: [String], before version: Int64) async throws {
            removed[type.identifier, default: []].formUnion(syncIDs)
        }
    }

    private func record() -> MealRecord {
        MealRecord(consumedAt: date, kind: .lunch, items: [
            MealItem(name: "Oats", quantity: 50, unit: .grams, basisAmount: 100,
                     basisNutrients: MealNutrients(proteinG: 10, sugarG: 0, sodiumMG: 60), source: "Fixture")
        ])
    }

    private func origin(_ object: HKSample) -> MealHealthSource {
        MealHealthSource(
            id: object.uuid, name: "Fixture", bundleIdentifier: "app.fixture",
            syncIdentifier: object.metadata?[HKMetadataKeySyncIdentifier] as? String,
            syncVersion: (object.metadata?[HKMetadataKeySyncVersion] as? NSNumber)?.int64Value
        )
    }

    @Test("Only dietary components may be shared. Glucose is read-only.")
    func permissions() {
        #expect(MealHealthService.writeTypes.count == 8)
        #expect(MealHealthService.readTypes == Set<HKObjectType>(MealHealthService.writeTypes))
        #expect(MealHealthService.glucoseReadTypes == [HKQuantityType(.bloodGlucose)])
        #expect(!MealHealthService.writeTypes.contains(HKQuantityType(.bloodGlucose)))
        #expect(!MealHealthService.readTypes.contains(HKQuantityType(.bloodGlucose)))
        #expect(!MealHealthService.readTypes.contains(HKCorrelationType(.food)))
    }

#if DEBUG
    @Test("UI nutrition fixtures require both flags, preserve identity and still validate export jobs")
    func isolatedFixture() async throws {
        #expect(MealHealthFixture(arguments: ["--ui-test-meal-health"]) == nil)
        #expect(MealHealthFixture(arguments: ["--uitesting"]) == nil)
        let flags = ["--uitesting", "--ui-test-meal-health"]
        let service = MealHealthService(arguments: flags)
        try await service.requestReadAccess()
        try await service.requestGlucoseReadAccess()
        try await service.requestWriteAccess()
        let foods = try await service.nutrition(in: day, excludingMealIDs: [])
        let again = try await service.nutrition(in: day, excludingMealIDs: [])
        #expect(foods.map(\.id) == again.map(\.id))
        try #require(foods.count == 2)
        #expect(foods[0].id != foods[1].id)
        #expect(foods[0].resembles(foods[1]))
        #expect(foods[0].date == day.start)
        #expect(try await service.glucose(in: day).isEmpty)
        let meal = record()
        try await service.sync(previous: nil, current: meal, version: 1)
        try await service.sync(previous: meal, current: nil, version: 2)
        await #expect(throws: MealHealthError.invalidRecord) {
            try await service.sync(previous: nil, current: nil, version: 3)
        }
        let failing = MealHealthService(arguments: flags + ["--ui-test-meal-health-fail"])
        await #expect(throws: MealHealthError.unavailable) {
            try await failing.sync(previous: nil, current: meal, version: 1)
        }
    }
#endif

    @Test("One correlation per confirmed food preserves zero, unknown energy and scaled sodium")
    func confirmedOnly() async throws {
        let store = Store()
        var meal = record()
        var estimate = meal.items[0].newItem()
        estimate.isEstimated = true
        var missing = meal.items[0].newItem()
        missing.quantity = nil
        meal.items += [estimate, missing]
        try await MealHealthWriter.sync(previous: nil, current: meal, version: 1, store: store)
        let foods = await store.foods
        #expect(foods.count == 1)
        let food = try #require(foods.first)
        #expect(food.objects.count == 3)
        #expect(food.metadata?[HKMetadataKeyFoodType] as? String == "Oats")
        #expect(food.objects(for: HKQuantityType(.dietaryEnergyConsumed)).isEmpty)
        let sodium = try #require(food.objects(for: HKQuantityType(.dietarySodium)).first as? HKQuantitySample)
        #expect(sodium.quantity.doubleValue(for: .gramUnit(with: .milli)) == 30)
        let sugar = try #require(food.objects(for: HKQuantityType(.dietarySugar)).first as? HKQuantitySample)
        #expect(sugar.quantity.doubleValue(for: .gram()) == 0)
        #expect(MealHealthWriter.mealID(from: origin(food).syncIdentifier) == meal.id)
        #expect(MealHealthWriter.mealID(from: origin(sodium).syncIdentifier) == meal.id)
        #expect(origin(sodium).syncIdentifier != origin(food).syncIdentifier)
    }

    @Test("A partial grant keeps a pending revision and a complete retry replaces the same food")
    func partialGrant() async throws {
        let meal = record()
        let restricted = Store([.protein])
        await #expect(throws: MealHealthError.partialAuthorization) {
            try await MealHealthWriter.sync(previous: nil, current: meal, version: 1, store: restricted)
        }
        let partial = try #require(await restricted.foods.first)
        #expect(partial.objects.count == 1)
        let full = Store()
        try await MealHealthWriter.sync(previous: nil, current: meal, version: 1, store: full)
        let replacement = try #require(await full.foods.first)
        #expect(origin(partial).syncIdentifier == origin(replacement).syncIdentifier)
        #expect((origin(replacement).syncVersion ?? 0) > (origin(partial).syncVersion ?? 0))
    }

    @Test("An edit crossing midnight preserves identity and cleanup waits for a successful save")
    func editAndDelete() async throws {
        let old = record()
        var updated = old
        updated.consumedAt = day.end
        updated.items[0].basisNutrients.sodiumMG = nil
        let store = Store(failOnce: true)
        await #expect(throws: MealHealthError.unavailable) {
            try await MealHealthWriter.sync(previous: old, current: updated, version: 2, store: store)
        }
        #expect(await store.removed.isEmpty)
        try await MealHealthWriter.sync(previous: old, current: updated, version: 2, store: store)
        let saved = try #require(await store.foods.first)
        #expect(saved.startDate == day.end)
        let foodID = try #require(origin(saved).syncIdentifier)
        let removed = await store.removed
        #expect(removed[HKQuantityType(.dietarySodium).identifier] == [foodID + ".sodium"])
        // Fiber could have been added and removed between two failed revisions.
        #expect(removed[HKQuantityType(.dietaryFiber).identifier] == [foodID + ".fiber"])
        #expect(removed[HKQuantityType(.dietaryProtein).identifier] == nil)
        try await MealHealthWriter.sync(previous: updated, current: nil, version: 3, store: store)
        let deleted = await store.removed
        #expect(deleted[HKCorrelationType(.food).identifier] == [foodID])
        #expect(deleted[HKQuantityType(.dietaryProtein).identifier] == [foodID + ".protein"])
        #expect(deleted[HKQuantityType(.bloodGlucose).identifier] == nil)
    }

    @Test("An imported source or a mismatched meal ID cannot authorize changes")
    func rejectsUnowned() async throws {
        let store = Store()
        var imported = record()
        imported.importedHealthID = UUID()
        await #expect(throws: MealHealthError.invalidRecord) {
            try await MealHealthWriter.sync(previous: nil, current: imported, version: 1, store: store)
        }
        await #expect(throws: MealHealthError.invalidRecord) {
            try await MealHealthWriter.sync(previous: record(), current: record(), version: 2, store: store)
        }
        #expect(await store.foods.isEmpty)
        #expect(await store.removed.isEmpty)
    }

    @Test("A correlation and a quantity query count each child once. Source and ID must both agree.")
    func deduplication() async throws {
        let store = Store()
        let meal = record()
        try await MealHealthWriter.sync(previous: nil, current: meal, version: 1, store: store)
        let foods = await store.foods
        let children = foods.flatMap { $0.objects.compactMap { $0 as? HKQuantitySample } }
        let extra = HKQuantitySample(type: HKQuantityType(.dietaryProtein), quantity: HKQuantity(unit: .gram(), doubleValue: 4),
                                     start: date, end: date)
        let nextDay = HKQuantitySample(type: extra.quantityType, quantity: extra.quantity, start: day.end, end: day.end)
        func read(_ bundle: String, excluding: Set<UUID>) -> [MealHealthFood] {
            MealHealthService.foods(correlations: foods, samples: children + [extra, extra, nextDay],
                                    in: day, excludingMealIDs: excluding, ownBundle: bundle, source: origin)
        }
        #expect(read("app.fixture", excluding: [meal.id]).map(\.id) == [extra.uuid])
        #expect(read("app.fixture", excluding: []).count == 2)
        let external = read("app.other", excluding: [meal.id])
        #expect(external.count == 2)
        #expect(MealNutrients.sum(external.map(\.nutrients)).proteinG == 9)
        let food = try #require(external.first { $0.name != nil })
        #expect(food.samples.count == 3)
        #expect(food.resembles(meal))
        let candidateID = UUID()
        let outside = MealHealthFood(
            id: candidateID, name: food.name, date: date, nutrients: food.nutrients,
            source: MealHealthSource(id: candidateID, name: "Other", bundleIdentifier: "other.app"),
            samples: []
        )
        #expect(food.resembles(outside))
        #expect(!food.resembles(food))
        var different = meal
        different.items[0].quantity = 75
        #expect(!food.resembles(different))
        different = meal
        different.consumedAt = day.end
        #expect(!food.resembles(different))
    }

    @Test("No measurements or a wholly unconfirmed meal produce no sample or destructive operation")
    func noValues() async throws {
        let store = Store()
        var unknown = record()
        unknown.items[0].quantity = nil
        await #expect(throws: MealHealthError.invalidRecord) {
            try await MealHealthWriter.sync(previous: nil, current: unknown, version: 1, store: store)
        }
        #expect(await store.foods.isEmpty)
        #expect(await store.removed.isEmpty)
        let empty = MealHealthService.foods(
            correlations: [], samples: [], in: day, excludingMealIDs: [], ownBundle: "fixture", source: origin
        )
        #expect(empty.isEmpty)
        let readings = try MealHealthService.readings([], in: day, unit: HKUnit(from: "mg/dL"), source: origin)
        #expect(readings.isEmpty)
    }

    @Test("Glucose retains IDs, source and sensor gaps, uses the preferred unit and excludes tomorrow")
    func glucoseReadings() throws {
        func sample(_ date: Date) -> HKQuantitySample {
            HKQuantitySample(type: HKQuantityType(.bloodGlucose), quantity: HKQuantity(unit: HKUnit(from: "mg/dL"), doubleValue: 90),
                             start: date, end: date)
        }
        let early = sample(date)
        let late = sample(date.addingTimeInterval(3_600))
        let samples = [late, sample(day.end), early]
        let mg = try MealHealthService.readings(samples, in: day, unit: HKUnit(from: "mg/dL"), source: origin)
        #expect(mg.map(\.id) == [early.uuid, late.uuid])
        #expect(mg.map(\.date) == [early.startDate, late.startDate])
        #expect(mg.first?.source == origin(early))
        #expect(mg.first?.value == 90)
        let unit = HKUnit.moleUnit(with: .milli, molarMass: HKUnitMolarMassBloodGlucose).unitDivided(by: .liter())
        let mmol = try MealHealthService.readings(samples, in: day, unit: unit, source: origin)
        #expect(mmol.first?.unit == "mmol/L")
        #expect(abs((mmol.first?.value ?? 0) - 4.9957) < 0.001)
        #expect(throws: MealHealthError.unsupportedUnit) {
            try MealHealthService.readings(samples, in: day, unit: .count(), source: origin)
        }
    }
}
