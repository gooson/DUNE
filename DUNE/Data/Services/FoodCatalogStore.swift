import Foundation
import SwiftData
import CryptoKit
import zlib

private enum FoodSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [CatalogFood.self] }
}

@Model
private final class CatalogFood {
    #Index<CatalogFood>([\.nameKey], [\.barcode], [\.foodID])

    var foodID: String
    var nameKey: String
    var keywords: String
    var barcode: String?
    var payload: Data

    init(_ food: FoodCatalogEntry, payload: Data) {
        foodID = food.id
        let name = FoodCatalogEntry.searchKey(food.name)
        let brand = FoodCatalogEntry.searchKey(food.brand ?? "")
        nameKey = name
        keywords = brand + name + "|" + name + brand
        barcode = food.gtin.flatMap(MealGTIN.normalized)
        self.payload = payload
    }
}

/// Isolated from the personal store. Only public data enters this cache.
/// Each verified release has a separate database, including during an update.
actor FoodCatalogStore {
    static let shared = FoodCatalogStore()
    private static let basic = "food-kr"
    private static let suggestions = ["현미밥", "쌀밥", "비빔밥", "소불고기", "배추김치", "미역국", "시금치나물"]
    private let directory: URL
    private let selectionURL: URL
    private let resources: Bundle
    private var containers: [String: ModelContainer] = [:]
    private var pending: [String: Task<ModelContainer, Error>] = [:]

    init(
        directory: URL = URL.cachesDirectory.appending(path: "PublicFoodCatalog"),
        selectionURL: URL = URL.applicationSupportDirectory.appending(path: "FoodCatalogPacks.json"),
        resources: Bundle = .main
    ) {
        self.directory = directory
        self.selectionURL = selectionURL
        self.resources = resources
    }

    func installedPacks() throws -> Set<FoodCatalogPack> {
        guard FileManager.default.fileExists(atPath: selectionURL.path) else { return [] }
        return try JSONDecoder().decode(Set<FoodCatalogPack>.self, from: Data(contentsOf: selectionURL))
    }

    func setInstalled(_ installed: Bool, pack: FoodCatalogPack) async throws {
        // Continue serving the current selection until the new store is complete.
        guard try installedPacks().contains(pack) != installed else { return }
        let store = try await container(for: pack.rawValue)
        try Task.checkCancellation()
        var selected = try installedPacks()
        if installed {
            selected.insert(pack)
        } else {
            // Only this optional public pack lives in this container. The
            // bundled release is retained so a later reinstall works offline.
            try store.erase()
            containers[pack.rawValue] = nil
            selected.remove(pack)
        }
        try FileManager.default.createDirectory(at: selectionURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(selected).write(to: selectionURL, options: .atomic)
    }

    func search(_ query: String, limit: Int = 30) async throws -> [FoodCatalogEntry] {
        guard limit > 0 else { return [] }
        let key = FoodCatalogEntry.searchKey(String(query.prefix(160)))
        let maximum = min(limit, 100)
        if key.isEmpty {
            guard query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
            let basic = try await container(for: Self.basic)
            try Task.checkCancellation()
            let context = ModelContext(basic)
            return try Self.suggestions.prefix(maximum).compactMap { name in
                try matches(name, in: context, limit: 1, exact: true).first
            }
        }
        var results: [FoodCatalogEntry] = []
        let installed = try installedPacks()
        for name in [Self.basic] + installed.map(\.rawValue).sorted() {
            let store = try await container(for: name)
            try Task.checkCancellation()
            let context = ModelContext(store)
            results += try matches(key, in: context, limit: maximum, exact: true)
            results += try matches(key, in: context, limit: maximum * 2, exact: false)
        }
        let ranked = results.map { food -> (FoodCatalogEntry, Int) in
            let name = FoodCatalogEntry.searchKey(food.name)
            let rank = name == key ? 0 : name.hasPrefix(key) ? 1 : 2
            return (food, rank)
        }
        return ranked.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            if lhs.0.name.count != rhs.0.name.count { return lhs.0.name.count < rhs.0.name.count }
            return lhs.0.id < rhs.0.id
        }.prefix(maximum).map(\.0)
    }

    private func matches(
        _ key: String, in context: ModelContext, limit: Int, exact: Bool
    ) throws -> [FoodCatalogEntry] {
        let predicate: Predicate<CatalogFood>
        if exact {
            predicate = #Predicate<CatalogFood> { $0.nameKey == key }
        } else {
            predicate = #Predicate<CatalogFood> { $0.nameKey != key && $0.keywords.contains(key) }
        }
        var fetch = FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\CatalogFood.foodID)])
        fetch.fetchLimit = limit
        let decoder = JSONDecoder()
        return try context.fetch(fetch).map { try decoder.decode(FoodCatalogEntry.self, from: $0.payload) }
    }

    func lookup(barcode: String) async throws -> [FoodCatalogEntry] {
        guard let code = MealGTIN.normalized(barcode) else { return [] }
        // The Korean files have manufacturing report numbers, not GTINs.
        guard try installedPacks().contains(.foundationUS) else { return [] }
        let store = try await container(for: FoodCatalogPack.foundationUS.rawValue)
        let fetch = FetchDescriptor<CatalogFood>(predicate: #Predicate { $0.barcode == code })
        let decoder = JSONDecoder()
        return try ModelContext(store).fetch(fetch).map { try decoder.decode(FoodCatalogEntry.self, from: $0.payload) }
    }

    private func container(for name: String) async throws -> ModelContainer {
        if let ready = containers[name] { return ready }
        if let task = pending[name] { return try await task.value }
        let task = Task.detached(priority: .userInitiated) { [directory, resources] in
            try FoodPackLoader.open(name, directory: directory, resources: resources)
        }
        pending[name] = task
        defer { pending[name] = nil }
        let store = try await task.value
        containers[name] = store
        return store
    }
}

private enum FoodPackLoader {
    private struct Manifest: Decodable {
        let version: Int
        let sha256: String
        let size: Int
        let count: Int
    }

    enum Failure: Error {
        case invalidPack
    }

    static func open(_ name: String, directory: URL, resources: Bundle) throws -> ModelContainer {
        let decoder = JSONDecoder()
        guard let index = resources.url(forResource: "food-manifest", withExtension: "json"),
              let url = resources.url(forResource: name, withExtension: "bin"),
              let info = try decoder.decode([String: Manifest].self, from: Data(contentsOf: index))[name],
              info.version == 1, (1...64_000_000).contains(info.size), info.count > 0 else {
            throw Failure.invalidPack
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let database = directory.appending(path: "\(name)-v1-\(info.sha256).sqlite")
        let schema = Schema(versionedSchema: FoodSchema.self)
        let config = ModelConfiguration(name, schema: schema, url: database, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: config)
        var context = ModelContext(container)
        let count = try context.fetchCount(FetchDescriptor<CatalogFood>())
        if count == info.count { return container }
        let packed = try Data(contentsOf: url)
        let digest = SHA256.hash(data: packed).map { String(format: "%02x", $0) }.joined()
        guard digest == info.sha256 else { throw Failure.invalidPack }
        let raw = try unpack(packed, size: info.size)
        // A terminated import can only leave a partial cache for this exact pack.
        if count > 0 { try context.delete(model: CatalogFood.self) }
        var inserted = 0
        for line in raw.split(separator: UInt8(10)) {
            let food = try decoder.decode(FoodCatalogEntry.self, from: line)
            guard food.basisAmount.isFinite, food.basisAmount > 0, food.nutrients.isValid,
                  food.gtin.map({ MealGTIN.normalized($0) != nil }) ?? true else {
                throw Failure.invalidPack
            }
            context.insert(CatalogFood(food, payload: Data(line)))
            inserted += 1
            if inserted.isMultiple(of: 1_000) {
                try context.save()
                context = ModelContext(container)
            }
        }
        guard inserted == info.count else { throw Failure.invalidPack }
        try context.save()
        return container
    }

    private static func unpack(_ input: Data, size: Int) throws -> Data {
        var output = Data(count: size)
        var length = uLongf(size)
        let status = output.withUnsafeMutableBytes { destination in
            input.withUnsafeBytes { source in
                uncompress(destination.bindMemory(to: Bytef.self).baseAddress, &length,
                           source.bindMemory(to: Bytef.self).baseAddress, uLong(input.count))
            }
        }
        guard status == Z_OK, length == size else { throw Failure.invalidPack }
        return output
    }
}
