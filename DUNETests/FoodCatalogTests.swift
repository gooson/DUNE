import Foundation
import Testing
@testable import DUNE

@Suite("Food catalog", .serialized)
struct FoodCatalogTests {
    @Test("Search folds Korean spacing, punctuation, canonical Unicode and common aliases")
    func searchKeys() {
        #expect(FoodCatalogEntry.searchKey(" 현 미-밥".decomposedStringWithCanonicalMapping) == "현미밥")
        #expect(FoodCatalogEntry.searchKey("계란 프라이") == "달걀후라이")
        #expect(FoodCatalogEntry.searchKey("Sinto Gourmet") == "sintogourmet")
    }

    @Test("Public Korean foods preserve units, source collisions, unknowns and zeroes")
    func koreanFoods() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        let suggestions = try await store.search("", limit: 2)
        #expect(suggestions.map(\.name) == ["현미밥", "쌀밥"])
        #expect(try await store.search("밥", limit: -1).isEmpty)
        #expect(try await store.search("...").isEmpty)
        // Hundreds of meat-containing entries sort before the first prefix
        // by source ID. The fetch limit must apply after choosing match kind.
        let meat = try await store.search("고기", limit: 1)
        #expect(meat.first?.name.hasPrefix("고기") == true)
        let results = try await store.search("현 미 밥")
        let rice = try #require(results.first)
        #expect(rice.sourceID == "D101-050000000-0001")
        #expect(rice.source == "식품의약품안전처")
        #expect(rice.basisAmount == 100 && rice.basisUnit == .grams)
        #expect(rice.packageAmount == 230 && rice.servingAmount == nil)
        #expect(rice.nutrients.energyKcal == 172 && rice.nutrients.sugarG == 0)
        #expect(results.contains { $0.basisUnit == .milliliters && $0.nutrients.energyKcal == 120 })
        let shrimp = try await store.search("새우류 젓새우 전체 젓갈")
            .filter { $0.sourceID == "R211-717273971-0000" }
        #expect(Set(shrimp.map(\.id)).count == 2)
        #expect(Set(shrimp.compactMap(\.nutrients.energyKcal)) == [60, 70])
        #expect(shrimp.allSatisfy { $0.nutrients.sugarG == nil })
    }

    @Test("USDA products use canonical GTIN and are available only in an enabled pack")
    func barcode() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        #expect(try await store.lookup(barcode: "852375003021").isEmpty)
        try await store.setInstalled(true, pack: .foundationUS)
        let reloaded = makeStore(directory)
        #expect(try await reloaded.installedPacks() == [.foundationUS])
        let product = try #require(try await reloaded.lookup(barcode: "0852375003021").first)
        #expect(product.sourceID == "516913")
        #expect(product.brand == "Sinto Gourmet" && product.gtin == "852375003021")
        #expect(product.nutrients.sodiumMG == 485 && product.servingAmount == 103)
        #expect(try await reloaded.lookup(barcode: "852375003022").isEmpty)
        #expect(try await reloaded.lookup(barcode: "12345670").isEmpty)
        try await reloaded.setInstalled(false, pack: .foundationUS)
        #expect(try await reloaded.lookup(barcode: "852375003021").isEmpty)
        #expect(try await makeStore(directory).installedPacks().isEmpty)
    }

    @Test("USDA branded ml and MLT products keep the volume basis and serving")
    func brandedVolumes() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        try await store.setInstalled(true, pack: .foundationUS)
        let liquid = try #require(try await store.lookup(barcode: "0804551196935").first)
        #expect(liquid.sourceID == "1091725" && liquid.source == "USDA FoodData Central")
        #expect(liquid.basisUnit == .milliliters && liquid.basisAmount == 100)
        #expect(liquid.servingAmount == 30 && liquid.nutrients.energyKcal == 33)
        let sauce = try #require(try await store.lookup(barcode: "0684191858024").first)
        #expect(sauce.sourceID == "2622729" && sauce.release == "2023-08-31")
        #expect(sauce.basisUnit == .milliliters && sauce.basisAmount == 100)
        #expect(sauce.servingAmount == 5 && sauce.nutrients.sodiumMG == 500)
    }

    @Test("Manufacturing report numbers do not create barcodes")
    func processedFoods() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = makeStore(directory)
        try await store.setInstalled(true, pack: .processedKR)
        let product = try #require(try await store.search("반시고구마").first)
        #expect(product.reportNumber == "201405230103")
        #expect(product.gtin == nil && product.packageAmount == 60)
        try await store.setInstalled(false, pack: .processedKR)
        #expect(try await store.search("반시고구마").isEmpty)
    }

    @Test("Disabling a purged pack skips import and preserves other files")
    func removePurgedPack() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let selection = directory.appending(path: "selection.json")
        try JSONEncoder().encode([FoodCatalogPack.processedKR]).write(to: selection)
        let digest = String(repeating: "a", count: 64)
        let stale = "food-products-v1-\(digest).sqlite"
        let keep = ["food-products-not-a-database", "food-us-v1-\(digest).sqlite", "meals.store"]
        for file in [stale, stale + "-wal"] + keep {
            try Data().write(to: directory.appending(path: file))
        }
        let store = makeStore(directory)
        try await store.setInstalled(false, pack: .processedKR)
        #expect(try await store.installedPacks().isEmpty)
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(Set(files) == Set(keep + ["selection.json"]))
    }

    @Test("Removing an optional pack cannot cancel an in-flight search or republish stale food")
    func concurrentRemoval() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode([FoodCatalogPack.foundationUS])
            .write(to: directory.appending(path: "selection.json"))
        let store = makeStore(directory)
        async let lookup = store.lookup(barcode: "852375003021")
        try await store.setInstalled(false, pack: .foundationUS)
        _ = try await lookup
        #expect(try await store.lookup(barcode: "852375003021").isEmpty)
        try await store.setInstalled(true, pack: .foundationUS)
        #expect(try await store.lookup(barcode: "852375003021").first?.sourceID == "516913")
    }

    private func makeStore(_ directory: URL) -> FoodCatalogStore {
        FoodCatalogStore(directory: directory, selectionURL: directory.appending(path: "selection.json"))
    }
}
