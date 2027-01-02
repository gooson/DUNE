import Foundation
import Testing
@testable import DUNE

@MainActor
struct MealNutritionTests {
    private func food(amount: Double? = 150) -> MealItem {
        MealItem(name: "Rice", quantity: amount, unit: .grams, basisAmount: 100,
                 basisNutrients: MealNutrients(energyKcal: 130, carbohydratesG: 28, proteinG: 3, fatG: 0),
                 source: "Fixture")
    }

    @Test func recognizedFoodKeepsIdentityAcrossLinkChangesAndRemoval() throws {
        let original = MealItem.fromPhoto(MealPhotoCandidate(
            name: "누룽지 토종닭백숙 (넉넉한누룽지죽)", evidence: "설명", estimatedAmount: nil
        ))
        var soup = MealItem(name: "닭백숙", quantity: 999, unit: .milliliters, basisAmount: 100,
                            basisNutrients: MealNutrients(energyKcal: 56), source: "Fixture",
                            sourceID: "soup", sourceRelease: "v1", packageAmount: 610)
        var linked = original.linkingNutrition(from: soup)
        #expect(linked.id == original.id && linked.displayName == original.name)
        #expect(linked.nutritionReferenceName == "닭백숙")
        #expect(linked.sourceID == soup.sourceID && linked.sourceRelease == "v1")
        #expect(linked.quantity == nil && linked.packageAmount == 610)
        #expect(!linked.consumedNutrients.hasKnownValue)
        linked.quantity = 305
        #expect(abs((linked.consumedNutrients.energyKcal ?? 0) - 170.8) < 0.001)
        linked.name = "저녁 저녁"
        soup.name = "다른 음식"
        soup.sourceID = "other"
        let changed = linked.linkingNutrition(from: soup)
        #expect(changed.displayName == "저녁 저녁" && changed.nutritionReferenceName == "다른 음식")
        #expect(changed.quantity == 305 && changed.id == original.id)
        #expect(changed.linkingNutrition(from: food()).quantity == nil)
        let detached = changed.unlinkingNutrition()
        #expect(detached.isRecognizedFood && detached.name == linked.name && detached.id == original.id)
        #expect(detached.sourceID == nil && detached.nutritionReferenceName == nil && detached.sourceRelease == nil)
        #expect(detached.quantity == 305 && detached.packageAmount == nil && !detached.basisNutrients.hasKnownValue)
        #expect(detached.isValid)
        var unknown = detached
        unknown.quantity = nil
        let earlier = try #require(food().withPieces(2, grams: 50))
        #expect(unknown.linkingNutrition(from: earlier).quantity == nil)
        var padded = detached
        padded.name = " " + detached.name + " "
        #expect(padded.favoriteKey == detached.favoriteKey)
    }

    @Test func recognizedNamesSurviveStorageAndDoNotCollideWithFavorites() throws {
        let store = try MealStore(inMemory: true)
        var reference = food()
        reference.sourceID = "rice"
        let oldBytes = try JSONEncoder().encode(reference)
        #expect(!String(decoding: oldBytes, as: UTF8.self).contains("recognizedFood"))
        #expect(try JSONDecoder().decode(MealItem.self, from: oldBytes) == reference)
        let candidate = MealPhotoCandidate(name: "Rice bowl", evidence: "private observation", estimatedAmount: 120)
        var item = MealItem.fromPhoto(candidate).linkingNutrition(from: reference)
        item.isEstimated = false
        let meal = MealRecord(consumedAt: Date.now.addingTimeInterval(-60), kind: .lunch, items: [item])
        try store.save(meal)
        let loaded = try #require(store.records(on: meal.consumedAt).first?.items.first)
        #expect(loaded == item && loaded.nutritionReferenceName == "Rice")
        #expect(!String(decoding: try JSONEncoder().encode(loaded), as: UTF8.self).contains(candidate.evidence))
        // Editing an existing meal can create another favorite with the same item UUID.
        var another = item
        another.name = "Lunch plate"
        for value in [reference, item, another] { try store.toggleFavorite(value) }
        let favorites = try store.favorites()
        #expect(favorites.filter { $0.id == item.id }.count == 2)
        #expect(Set(favorites.map(\.favoriteKey)).count == 3)
        try store.toggleFavorite(another)
        #expect(try store.favorites().contains(item))
        #expect(try !store.favorites().contains(another))
    }

    @Test func historyUsesLocalDaysAndKnownValues() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let end = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9)))
        let before = end.addingTimeInterval(-1)
        var partial = food()
        partial.basisNutrients = MealNutrients(proteinG: 10)
        let meals = [
            MealRecord(consumedAt: before, kind: .dinner, items: [food(), food()]),
            MealRecord(consumedAt: end, kind: .breakfast, items: [partial])
        ]
        let history = MealHistory(records: meals, endingOn: end, count: 7, calendar: calendar)
        #expect(history.days.count == 7)
        #expect(history.days[5].records.count == 1)
        #expect(history.days[6].records.count == 1)
        #expect(history.average(\.energyKcal).value == 390)
        #expect(history.average(\.energyKcal).count == 1)
        #expect(history.average(\.proteinG).value == 12)
        #expect(history.average(\.fatG).value == 0)
        #expect(history.average(\.sodiumMG).value == nil)
    }

    @Test func repeatDraftPreservesPortionsAndSeparatesIdentity() throws {
        let store = try MealStore(inMemory: true)
        var original = MealRecord(consumedAt: .now, kind: .lunch, items: [food()], hasExplicitPortions: true)
        try store.save(original)
        let draft = try #require(original.repeatDraft(at: .now))
        #expect(draft.id != original.id)
        #expect(draft.items.first?.id != original.items.first?.id)
        #expect(draft.nutrients == original.nutrients)
        #expect(draft.hasExplicitPortions == true)
        try store.save(draft)
        #expect(try store.records(on: .now).count == 2)
        original.importedHealthID = UUID()
        #expect(original.repeatDraft(at: .now) == nil)
    }

    @Test func pieceWeightAndLegacyRecords() throws {
        var bread = food(amount: 65)
        bread.name = "소금빵"
        bread.sourceID = "salt-bread"
        bread.packageAmount = 65
        bread.basisNutrients = MealNutrients(energyKcal: 318, proteinG: 9.23)
        let original = MealRecord(consumedAt: .now, kind: .snack, items: (0..<4).map { _ in bread.newItem() })
        let legacy = try JSONDecoder().decode(MealRecord.self, from: JSONEncoder().encode(original))
        let group = try #require(legacy.legacyBreadGroup(for: legacy.items[0]))
        let combined = group.combined
        #expect(group.ids.count == 4)
        #expect(legacy.legacyBreadGroup(for: legacy.items[1]) == nil)
        #expect(combined.pieceCount == 4)
        #expect(combined.quantity == 260)
        let energy = try #require(combined.consumedNutrients.energyKcal)
        #expect(abs(energy - 826.8) < 0.000001)
        #expect(MealDisplay.value(energy) == MealDisplay.value(826.8))
        let three = try #require(combined.withPieces(3, grams: 65))
        #expect(three.quantity == 195)
        let reducedEnergy = try #require(three.consumedNutrients.energyKcal)
        #expect(abs(reducedEnergy - 620.1) < 0.000001)
        #expect(three.consumedNutrients.proteinG?.rounded() == 18)
        #expect(three.withPieces(0.5, grams: 65)?.quantity == 32.5)
        #expect(three.withPieces(0, grams: 65) == nil)
        #expect(three.withPieces(1, grams: .nan) == nil)
        #expect(three.withPieces(2, grams: 60_000) == nil)
        #expect(three.withPieces(0.25, grams: 65) == nil)
        let store = try MealStore(inMemory: true)
        try store.save(original)
        let reloaded = try #require(store.records(on: original.consumedAt).first)
        #expect(reloaded.legacyBreadGroup(for: reloaded.items[0]) == nil)
        #expect(reloaded.items.count == 4)
        var saved = original
        saved.items = [three]
        try store.save(saved)
        #expect(try store.records(on: saved.consumedAt).first?.items.first?.pieceCount == 3)
    }

    @Test func distinctFoodsKeepTheirOwnAmounts() {
        var bread = food(amount: 65)
        bread.name = "소금빵"
        bread.sourceID = "bread"
        bread.packageAmount = 65
        var other = bread.newItem()
        #expect(bread.addingPieces(from: other) == nil)
        #expect(bread.addingPieces(from: other, allowLegacy: true)?.pieceCount == 2)
        if let three = bread.withPieces(3, grams: 0.1), let one = bread.withPieces(1, grams: 0.1) {
            #expect(three.addingPieces(from: one)?.pieceCount == 4)
        } else {
            Issue.record("Expected a valid fractional weight")
        }
        other.quantity = 70
        #expect(bread.addingPieces(from: other, allowLegacy: true) == nil)
        other.quantity = 65
        other.sourceID = "other"
        #expect(bread.addingPieces(from: other, allowLegacy: true) == nil)
        other.sourceID = bread.sourceID
        other.basisNutrients.energyKcal = 200
        #expect(bread.addingPieces(from: other, allowLegacy: true) == nil)
        other.unit = .milliliters
        #expect(other.withPieces(2, grams: 65) == nil)
        other.hasAbsoluteNutrients = true
        #expect(other.withPieces(2, grams: 65) == nil)
    }

    @Test func recentFoodsUseLastMealAndMatchNamesButNotBarcodes() throws {
        let store = try MealStore(inMemory: true)
        var item = food(amount: 65)
        item.name = "소금빵 소금빵"
        item.source = "식품의약품안전처 · 이디야"
        item.sourceID = "bread"
        item.packageAmount = 65
        let date = Date.now.addingTimeInterval(-120)
        #expect(item.displayName == "소금빵")
        #expect(item.name == "소금빵 소금빵")
        var manual = item
        manual.sourceID = nil
        #expect(manual.displayName == manual.name)
        let two = try #require(item.withPieces(2, grams: 65))
        let latest = MealRecord(consumedAt: date, kind: .snack, items: [two])
        try store.save(latest)
        try store.save(MealRecord(consumedAt: date.addingTimeInterval(-3600), kind: .lunch, items: [item.newItem(), food()]))
        let recent = try store.recentFoods()
        #expect(recent.count == 2)
        let bread = try #require(recent.first)
        #expect(bread.consumedAt == date)
        #expect(bread.item.pieceCount == 2)
        #expect(bread.item.name == item.name)
        #expect(bread.item.addingPieces(from: two.newItem())?.pieceCount == 4)
        #expect(bread.matches(" 소 금 "))
        #expect(bread.matches("이디야 소금빵"))
        #expect(!bread.matches("12345678"))
        #expect(!bread.matches("!"))
        #expect(!bread.matches("Rice"))
        #expect(recent[1].matches("rice"))
    }

    @Test func scaleAndPartialSummary() {
        let item = food()
        #expect(item.consumedNutrients.energyKcal == 195)
        #expect(item.consumedNutrients.carbohydratesG == 42)
        #expect(item.consumedNutrients.fatG == 0)
        #expect(item.consumedNutrients.sodiumMG == nil)
        let record = MealRecord(consumedAt: .now, kind: .lunch, items: [item, food(amount: nil)])
        let summary = MealNutritionSummary(records: [record])
        #expect(summary.nutrients.energyKcal == 195)
        #expect(summary.incompleteItems == 1)
        #expect(summary.items == 2)
    }

    @Test func storeEditDateAndDelete() throws {
        let store = try MealStore(inMemory: true)
        let date = Calendar.current.startOfDay(for: .now).addingTimeInterval(-3600)
        var meal = MealRecord(consumedAt: date, kind: .dinner, items: [food()])
        try store.save(meal)
        #expect(try store.records(on: date).map(\.id) == [meal.id])
        meal.consumedAt = date.addingTimeInterval(-86400)
        try store.save(meal)
        #expect(try store.records(on: date).isEmpty)
        #expect(try store.records(on: meal.consumedAt).map(\.id) == [meal.id])
        try store.delete(meal.id)
        #expect(try store.records(on: meal.consumedAt).isEmpty)
    }

    @Test func invalidAndDuplicateImport() throws {
        let store = try MealStore(inMemory: true)
        var item = food()
        item.quantity = .nan
        #expect(!item.isValid)
        let id = UUID()
        let meal = MealRecord(consumedAt: .now, kind: .lunch, items: [food()], importedHealthID: id)
        try store.save(meal)
        let duplicate = MealRecord(consumedAt: .now.addingTimeInterval(-86400), kind: .lunch, items: [food()], importedHealthID: id)
        #expect(throws: MealStoreError.self) { try store.save(duplicate) }
    }

    @Test func importedSnapshotsCannotBeReusedOrExported() throws {
        let store = try MealStore(inMemory: true)
        let evidence = MealSourceEvidence(
            id: UUID(), name: "Other app", bundleIdentifier: "fixture.source", version: "2",
            device: "Fixture sensor", children: [
                MealSourceEvidence(id: UUID(), name: "Other app", bundleIdentifier: "fixture.source")
            ]
        )
        var item = food(amount: nil)
        item.hasAbsoluteNutrients = true
        item.importedEvidence = evidence
        let imported = MealRecord(consumedAt: .now, kind: .lunch, items: [item], importedHealthID: evidence.id)
        try store.save(imported)
        let saved = try #require(try store.records(on: imported.consumedAt).first)
        #expect(saved.items.first?.importedEvidence == evidence)
        #expect(saved.items.first?.consumedNutrients.energyKcal == 130)
        #expect(try store.recentItems().isEmpty)
        #expect(throws: MealStoreError.self) { try store.toggleFavorite(item) }
        #expect(throws: MealStoreError.self) { try store.queueExport(imported.id) }

        // Existing imported records may lack detailed evidence. They remain
        // readable while their absolute nutrient totals remain non-reusable.
        item.importedEvidence = nil
        let legacy = MealRecord(consumedAt: .now, kind: .lunch, items: [item], importedHealthID: UUID())
        try store.save(legacy)
        #expect(try store.recentItems().isEmpty)
        let cloned = MealRecord(consumedAt: .now, kind: .lunch, items: [item.newItem()])
        #expect(!cloned.isValid)
        #expect(throws: MealStoreError.self) { try store.save(cloned, exportRequested: true) }
        #expect(throws: MealStoreError.self) { try store.save(cloned) }
        #expect(try store.pendingExports().isEmpty)
        #expect(try store.records(on: imported.consumedAt).count == 2)

        let local = MealRecord(consumedAt: .now, kind: .lunch, items: [food()])
        try store.save(local)
        try store.toggleFavorite(local.items[0])
        #expect(try store.recentItems().map(\.id) == [local.items[0].id])
        #expect(try store.favorites().map(\.id) == [local.items[0].id])
    }

    @Test func savingWithExportRequestCommitsTheMealAndItsJobTogether() throws {
        let store = try MealStore(inMemory: true)
        let invalid = MealRecord(consumedAt: .now, kind: .lunch, items: [food(amount: nil)])
        #expect(throws: MealStoreError.self) { try store.save(invalid, exportRequested: true) }
        #expect(try store.records(on: invalid.consumedAt).isEmpty)
        #expect(try store.pendingExports().isEmpty)

        var meal = MealRecord(consumedAt: .now, kind: .lunch, items: [food()])
        try store.save(meal, exportRequested: true)
        let persisted = try #require(try store.records(on: meal.consumedAt).first)
        let first = try #require(try store.pendingExports().first)
        #expect(first.version == 1)
        #expect(first.target == persisted)

        meal.items[0].quantity = 200
        try store.save(meal)
        let updated = try #require(try store.pendingExports().first)
        #expect(updated.version == 2)
        #expect(updated.target?.items.first?.quantity == 200)
    }

    @Test func exportQueueSurvivesEditsAndDelete() async throws {
        let store = try MealStore(inMemory: true)
        var meal = MealRecord(consumedAt: .now, kind: .lunch, items: [food()])
        try store.save(meal)
        try store.queueExport(meal.id)
        let first = try #require(try store.exportJob(for: meal.id))
        #expect(first.version == 1)
        meal.items = [food(amount: 100)]
        try store.save(meal)
        let updated = try #require(try store.exportJob(for: meal.id))
        #expect(updated.version == 2)
        #expect(updated.previous?.items.count == 1)
        #expect(updated.target?.items.first?.quantity == 100)
        try await store.syncPendingExports { job in #expect(job.id == meal.id) }
        #expect(try store.pendingExports().isEmpty)
        try store.delete(meal.id)
        let deleted = try #require(try store.pendingExports().first)
        #expect(deleted.target == nil)
        #expect(deleted.previous?.id == meal.id)
        try await store.syncPendingExports { _ in }
        #expect(try store.pendingExports().isEmpty)
    }
}
