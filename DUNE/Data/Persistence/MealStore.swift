import Foundation
import Observation
import SwiftData

@Model
final class MealRecordEntity {
    #Index<MealRecordEntity>([\.consumedAt], [\.importedHealthID])
    @Attribute(.unique) var id: UUID
    var consumedAt: Date
    var importedHealthID: UUID?
    var payload: Data

    init(record: MealRecord) throws {
        id = record.id
        consumedAt = record.consumedAt
        importedHealthID = record.importedHealthID
        payload = try JSONEncoder().encode(record)
    }
}

@Model
final class MealFavoriteEntity {
    @Attribute(.unique) var key: String
    var payload: Data
    var updatedAt: Date

    init(item: MealItem) throws {
        key = item.favoriteKey
        payload = try JSONEncoder().encode(item)
        updatedAt = .now
    }
}

@Model
final class MealExportEntity {
    #Index<MealExportEntity>([\.pending])
    @Attribute(.unique) var id: UUID
    var payload: Data
    var pending: Bool

    init(job: MealExportJob) throws {
        id = job.id
        payload = try JSONEncoder().encode(job)
        pending = job.pending
    }
}

private enum MealLocalSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [MealRecordEntity.self, MealFavoriteEntity.self, MealExportEntity.self] }
}

enum MealStoreError: Error {
    case unavailable, invalidRecord, missingRecord, alreadyImported, busy
}

@MainActor @Observable
final class MealStore {
    static let shared = MealStore()
    private var context: ModelContext?
    private(set) var revision = 0
    private(set) var isUnavailable = false
    private(set) var isExporting = false
    private var container: ModelContainer?

    private init() {
        do {
            #if DEBUG
            let inMemory = ProcessInfo.processInfo.arguments.contains("--uitesting")
            #else
            let inMemory = false
            #endif
            try open(inMemory: inMemory)
        } catch {
            isUnavailable = true
        }
    }

    init(inMemory: Bool) throws {
        try open(inMemory: inMemory)
    }

    private func open(inMemory: Bool) throws {
        let schema = Schema(versionedSchema: MealLocalSchema.self)
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            var directory = URL.applicationSupportDirectory.appending(path: "Meals", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                   attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            var resources = URLResourceValues()
            resources.isExcludedFromBackup = true
            try directory.setResourceValues(resources)
            config = ModelConfiguration("Meals", schema: schema, url: directory.appending(path: "meals.store"),
                                        cloudKitDatabase: .none)
        }
        let container = try ModelContainer(for: schema, configurations: config)
        self.container = container
        context = ModelContext(container)
        context?.autosaveEnabled = false
        #if DEBUG
        if inMemory && ProcessInfo.processInfo.arguments.contains("--ui-test-meal-history"),
           let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) {
            let oats = MealItem(name: "History oats", quantity: 100, unit: .grams, basisAmount: 100,
                                basisNutrients: MealNutrients(energyKcal: 300, carbohydratesG: 45, proteinG: 9, fatG: 7.5),
                                source: "Fixture")
            let record = MealRecord(consumedAt: yesterday, kind: .breakfast, items: [oats])
            context?.insert(try MealRecordEntity(record: record))
            try context?.save()
        }
        if inMemory && ProcessInfo.processInfo.arguments.contains("--ui-test-legacy-bread") {
            let bread = MealItem(name: "소금빵 소금빵", quantity: 65, unit: .grams, basisAmount: 100,
                                 basisNutrients: MealNutrients(energyKcal: 318, proteinG: 9.23),
                                 source: "식품의약품안전처 · 이디야", sourceID: "legacy-bread", packageAmount: 65)
            let record = MealRecord(consumedAt: .now, kind: .snack, items: (0..<4).map { _ in bread.newItem() })
            context?.insert(try MealRecordEntity(record: record))
            try context?.save()
        }
        #endif
        isUnavailable = false
    }

    func retryOpen() throws {
        guard context == nil else { return }
        #if DEBUG
        let inMemory = ProcessInfo.processInfo.arguments.contains("--uitesting")
        #else
        let inMemory = false
        #endif
        try open(inMemory: inMemory)
        revision += 1
    }

    func records(in interval: DateInterval) throws -> [MealRecord] {
        _ = revision
        let start = interval.start
        let end = interval.end
        let descriptor = FetchDescriptor<MealRecordEntity>(
            predicate: #Predicate { $0.consumedAt >= start && $0.consumedAt < end },
            sortBy: [SortDescriptor(\.consumedAt)])
        return try requiredContext().fetch(descriptor).map { try decode($0.payload, as: MealRecord.self) }
    }

    func records(on date: Date, calendar: Calendar = .current) throws -> [MealRecord] {
        guard let interval = calendar.dateInterval(of: .day, for: date) else { throw MealStoreError.invalidRecord }
        return try records(in: interval)
    }

    func recentItems() throws -> [MealItem] {
        try recentFoods().map(\.item)
    }

    private func recentMeals() throws -> [MealRecord] {
        _ = revision
        var descriptor = FetchDescriptor<MealRecordEntity>(
            predicate: #Predicate { $0.importedHealthID == nil },
            sortBy: [SortDescriptor(\.consumedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 30
        return try requiredContext().fetch(descriptor).map { try decode($0.payload, as: MealRecord.self) }
    }

    // Count uses across meals, not repeated pieces on a single plate.
    func photoHistory() throws -> [MealItem] {
        var seen = Set<String>()
        var recent: [MealItem] = []
        var counts: [String: Int] = [:]
        for meal in try recentMeals() {
            var keys = Set<String>()
            for item in meal.items where item.isReusable && !item.isEstimated {
                let key = item.favoriteKey
                if keys.insert(key).inserted { counts[key, default: 0] += 1 }
                if seen.insert(key).inserted { recent.append(item) }
            }
        }
        return recent.sorted { counts[$0.favoriteKey, default: 0] > counts[$1.favoriteKey, default: 0] }
    }

    func recentFoods() throws -> [RecentMealFood] {
        var seen = Set<String>()
        var recent: [RecentMealFood] = []
        for record in try recentMeals() {
            for item in record.items where item.isReusable && seen.insert(item.favoriteKey).inserted {
                recent.append(RecentMealFood(item: item, consumedAt: record.consumedAt))
                if recent.count == 20 { return recent }
            }
        }
        return recent
    }

    func favorites() throws -> [MealItem] {
        _ = revision
        return try requiredContext().fetch(FetchDescriptor<MealFavoriteEntity>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]))
            .map { try decode($0.payload, as: MealItem.self) }
            .filter(\.isReusable)
    }

    func toggleFavorite(_ item: MealItem) throws {
        let context = try requiredContext()
        guard item.isValid, item.isReusable else { throw MealStoreError.invalidRecord }
        try perform(context) {
            let key = item.favoriteKey
            let matching = try context.fetch(FetchDescriptor<MealFavoriteEntity>(predicate: #Predicate { $0.key == key }))
            if let entity = matching.first { context.delete(entity) }
            else { context.insert(try MealFavoriteEntity(item: item)) }
        }
    }

    func save(_ input: MealRecord, exportRequested: Bool = false) throws {
        let context = try requiredContext()
        guard !isExporting else { throw MealStoreError.busy }
        guard input.isValid, input.consumedAt <= .now.addingTimeInterval(60),
              !exportRequested || input.canExportToHealth else { throw MealStoreError.invalidRecord }
        var record = input
        if record.importedHealthID == nil { record.hasExplicitPortions = true }
        record.modifiedAt = .now
        try perform(context) {
            if let importedID = record.importedHealthID {
                let recordID = record.id
                let matches = try context.fetch(FetchDescriptor<MealRecordEntity>(predicate: #Predicate { $0.importedHealthID == importedID && $0.id != recordID }))
                guard matches.isEmpty else { throw MealStoreError.alreadyImported }
            }
            if let entity = try findRecord(record.id, in: context) {
                entity.consumedAt = record.consumedAt
                entity.importedHealthID = record.importedHealthID
                entity.payload = try JSONEncoder().encode(record)
            } else {
                context.insert(try MealRecordEntity(record: record))
            }
            if let export = try findExport(record.id, in: context) {
                var job = try decode(export.payload, as: MealExportJob.self)
                guard record.importedHealthID == nil else { throw MealStoreError.invalidRecord }
                job.revise(to: record)
                export.payload = try JSONEncoder().encode(job)
                export.pending = job.pending
            } else if exportRequested {
                context.insert(try MealExportEntity(job: MealExportJob(id: record.id, target: record, version: 1)))
            }
        }
    }

    func delete(_ id: UUID) throws {
        guard !isExporting else { throw MealStoreError.busy }
        let context = try requiredContext()
        try perform(context) {
            guard let entity = try findRecord(id, in: context) else { throw MealStoreError.missingRecord }
            if let export = try findExport(id, in: context) {
                var job = try decode(export.payload, as: MealExportJob.self)
                job.revise(to: nil)
                export.payload = try JSONEncoder().encode(job)
                export.pending = job.pending
            }
            context.delete(entity)
        }
    }

    func exportJob(for id: UUID) throws -> MealExportJob? {
        _ = revision
        return try findExport(id, in: requiredContext()).map { try decode($0.payload, as: MealExportJob.self) }
    }

    func pendingExports() throws -> [MealExportJob] {
        _ = revision
        return try requiredContext().fetch(FetchDescriptor<MealExportEntity>(predicate: #Predicate { $0.pending }))
            .map { try decode($0.payload, as: MealExportJob.self) }
    }

    func hasPendingExports() throws -> Bool {
        _ = revision
        var descriptor = FetchDescriptor<MealExportEntity>(predicate: #Predicate { $0.pending })
        descriptor.fetchLimit = 1
        return try !requiredContext().fetch(descriptor).isEmpty
    }

    func queueExport(_ id: UUID) throws {
        guard !isExporting else { throw MealStoreError.busy }
        let context = try requiredContext()
        try perform(context) {
            guard let entity = try findRecord(id, in: context) else { throw MealStoreError.missingRecord }
            let record = try decode(entity.payload, as: MealRecord.self)
            guard record.isValid, record.canExportToHealth else { throw MealStoreError.invalidRecord }
            if let export = try findExport(id, in: context) {
                var job = try decode(export.payload, as: MealExportJob.self)
                if !job.pending { job.revise(to: record) }
                export.payload = try JSONEncoder().encode(job)
                export.pending = job.pending
            } else {
                context.insert(try MealExportEntity(job: MealExportJob(id: id, target: record, version: 1)))
            }
        }
    }

    func syncPendingExports(ids: Set<UUID>? = nil, using operation: (MealExportJob) async throws -> Void) async throws {
        guard !isExporting else { throw MealStoreError.busy }
        isExporting = true
        defer { isExporting = false }
        let context = try requiredContext()
        var firstError: Error?
        for job in try pendingExports() where ids?.contains(job.id) ?? true {
            try Task.checkCancellation()
            do {
                try await operation(job)
                try perform(context) {
                    guard let entity = try findExport(job.id, in: context) else { throw MealStoreError.missingRecord }
                    var current = try decode(entity.payload, as: MealExportJob.self)
                    guard current.version == job.version else { throw MealStoreError.busy }
                    if current.target == nil {
                        context.delete(entity)
                    } else {
                        current.previous = current.target
                        current.pending = false
                        entity.pending = false
                        entity.payload = try JSONEncoder().encode(current)
                    }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
    }

    private func requiredContext() throws -> ModelContext {
        guard let context else { throw MealStoreError.unavailable }
        return context
    }

    private func perform(_ context: ModelContext, _ action: () throws -> Void) throws {
        do {
            try action()
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw error
        }
    }

    private func findRecord(_ id: UUID, in context: ModelContext) throws -> MealRecordEntity? {
        try context.fetch(FetchDescriptor<MealRecordEntity>(predicate: #Predicate { $0.id == id })).first
    }

    private func findExport(_ id: UUID, in context: ModelContext) throws -> MealExportEntity? {
        try context.fetch(FetchDescriptor<MealExportEntity>(predicate: #Predicate { $0.id == id })).first
    }

    private func decode<T: Decodable>(_ data: Data, as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}

extension MealStore {
    func cloudRecords() throws -> [MealRecord] {
        guard !isExporting else { throw MealStoreError.busy }
        let descriptor = FetchDescriptor<MealRecordEntity>(predicate: #Predicate { $0.importedHealthID == nil })
        return try requiredContext().fetch(descriptor).map { entity in
            let record = try decode(entity.payload, as: MealRecord.self)
            guard record.id == entity.id, record.importedHealthID == nil, record.isValid else {
                throw MealStoreError.invalidRecord
            }
            return record
        }
    }

    func applyCloudRecords(_ records: [UUID: MealRecord]) throws {
        let context = try requiredContext()
        guard !isExporting else { throw MealStoreError.busy }
        var remaining = records
        var changes = [(MealRecordEntity, MealRecord?)]()
        for entity in try context.fetch(FetchDescriptor<MealRecordEntity>()) {
            if entity.importedHealthID != nil {
                guard records[entity.id] == nil else { throw MealStoreError.alreadyImported }
                continue
            }
            let record = try decode(entity.payload, as: MealRecord.self)
            guard record.id == entity.id, record.importedHealthID == nil, record.isValid else {
                throw MealStoreError.invalidRecord
            }
            let replacement = remaining.removeValue(forKey: entity.id)
            if replacement != record { changes.append((entity, replacement)) }
        }
        guard !changes.isEmpty || !remaining.isEmpty else { return }
        var exports = [UUID: MealExportEntity]()
        if !changes.isEmpty {
            for export in try context.fetch(FetchDescriptor<MealExportEntity>()) {
                exports[export.id] = export
            }
        }
        try perform(context) {
            for (entity, replacement) in changes {
                let id = entity.id
                if let replacement {
                    entity.consumedAt = replacement.consumedAt
                    entity.payload = try JSONEncoder().encode(replacement)
                } else {
                    context.delete(entity)
                }
                // Only the original device's existing Health export job may be revised.
                if let export = exports[id] {
                    var job = try decode(export.payload, as: MealExportJob.self)
                    job.revise(to: replacement)
                    export.payload = try JSONEncoder().encode(job)
                    export.pending = job.pending
                }
            }
            for record in remaining.values {
                context.insert(try MealRecordEntity(record: record))
            }
        }
    }
}
