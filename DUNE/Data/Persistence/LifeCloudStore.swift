import Foundation
import SwiftData
import CryptoKit

/// Canonical, independently mergeable rows. An empty value is an explicit deletion.
/// Absence in a newly installed app never deletes an existing cloud row.
struct LifeCloudDocument: Codable, Equatable, Sendable {
    enum Failure: Error { case invalid, accountChanged, unavailable, changedDuringSync, conflict }

    var version = 1
    var rows: [String: Data] = [:]

    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    var fingerprints: [String: Data] {
        rows.mapValues { Data(SHA256.hash(data: $0)) }
    }

    static let tombstone = Data(SHA256.hash(data: Data()))

    struct Reconciliation {
        var upload: LifeCloudDocument
        var download: LifeCloudDocument
        var conflicts: Set<String>

        func checkpoint(previous: [String: Data]) -> [String: Data] {
            var updated = upload.fingerprints
            for key in conflicts { updated[key] = previous[key] }
            return updated
        }
    }

    private struct LogParent: Decodable { let parent: UUID }

    /// Keep conflicting rows on each side until the edits agree. A concurrent
    /// parent deletion also isolates its children, never uploading dangling logs.
    func reconcile(local: Self, base: [String: Data]) throws -> Reconciliation {
        guard version == 1, local.version == 1, base.keys.allSatisfy({ rows[$0] != nil }) else {
            throw Failure.invalid
        }
        var combined = self
        var conflicts = Set<String>()
        for key in Set(local.rows.keys).union(base.keys) {
            let candidate = local.rows[key] ?? Data()
            let before = base[key]
            let current = rows[key]
            if current == candidate || before == Data(SHA256.hash(data: candidate)) { continue }
            // A delayed Watch delivery may reach a new install before its first cloud read.
            // A known deletion wins over that replay, but not over a later explicit undo.
            if before == nil, current?.isEmpty == true, key.hasPrefix("intake/") { continue }
            if let current, before != Data(SHA256.hash(data: current)) {
                conflicts.insert(key)
            } else {
                combined.rows[key] = candidate
            }
        }
        var children = [String: Set<String>]()
        for side in [self, local] {
            for (key, value) in side.rows where !value.isEmpty {
                let parent: String
                if key.hasPrefix("log/") {
                    parent = "habit/" + (try JSONDecoder().decode(LogParent.self, from: value)).parent.uuidString
                } else if key.hasPrefix("pin/") {
                    parent = "habit/" + key.dropFirst(4)
                } else { continue }
                guard side.rows[parent]?.isEmpty == false else { throw Failure.invalid }
                children[parent, default: []].insert(key)
            }
        }
        for (parent, keys) in children {
            let deleted = combined.rows[parent]?.isEmpty != false
            if (deleted && keys.contains(where: { combined.rows[$0]?.isEmpty == false || conflicts.contains($0) }))
                || (conflicts.contains(parent) && (local.rows[parent] == nil || rows[parent]?.isEmpty == true)) {
                conflicts.insert(parent)
                conflicts.formUnion(keys)
            }
        }
        var result = Reconciliation(upload: combined, download: combined, conflicts: conflicts)
        for key in conflicts {
            result.upload.rows[key] = rows[key]
            result.download.rows[key] = local.rows[key]
        }
        return result
    }

    func values<T: Decodable>(_ kind: String, as type: T.Type) throws -> [UUID: T] {
        var result = [UUID: T]()
        for (key, data) in rows where key.hasPrefix(kind + "/") && !data.isEmpty {
            guard let id = UUID(uuidString: String(key.dropFirst(kind.count + 1))),
                  key == kind + "/" + id.uuidString else { throw Failure.invalid }
            result[id] = try JSONDecoder().decode(type, from: data)
        }
        return result
    }

    func applyingIntake(to ledger: IntakeLedger) throws -> IntakeLedger {
        var next = ledger
        let records = try values("intake", as: IntakeRecord.self)
        for (id, record) in records {
            guard record.id == id else { throw Failure.invalid }
            try record.validate(now: .now, allowance: 300)
            next.deleted.remove(id)
        }
        for (key, data) in rows where key.hasPrefix("intake/") && data.isEmpty {
            guard let id = UUID(uuidString: String(key.dropFirst(7))),
                  key == "intake/" + id.uuidString else { throw Failure.invalid }
            next.deleted.insert(id)
        }
        next.deleted.formUnion(Set(ledger.records.keys).subtracting(records.keys))
        next.records = records
        for (id, record) in records where record.inclusion == .pending {
            if let original = record.reviewAgainst, records[original] == nil {
                next.records[id]?.inclusion = .included
                next.records[id]?.reviewAgainst = nil
            }
        }
        return next
    }
}

@MainActor
struct LifeCloudStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    let meals: MealStore
    let defaults: UserDefaults

    func capture(ledger: IntakeLedger) throws -> LifeCloudDocument {
        guard !context.hasChanges else { throw LifeCloudDocument.Failure.unavailable }
        var document = LifeCloudDocument()
        try AppOwnedBackup.captureLifeHabits(context, into: &document)
        for record in ledger.records.values {
            document.rows["intake/" + record.id.uuidString] = try LifeCloudDocument.encode(record)
        }
        for record in try meals.cloudRecords() {
            document.rows["meal/" + record.id.uuidString] = try LifeCloudDocument.encode(record)
        }
        for id in LifeJournalPins.ids(defaults.string(forKey: LifeJournalPins.key) ?? "")
            where document.rows["habit/" + id.uuidString] != nil {
            document.rows["pin/" + id.uuidString] = Data("true".utf8)
        }
        return document
    }

    /// Each independent store reports its durable changes before the next write.
    enum CommittedStore: String { case meals = "meal/", intake = "intake/" }

    func apply(_ document: LifeCloudDocument, previous: LifeCloudDocument,
               ledger: IntakeLedger, didCommit: (CommittedStore) -> Void = { _ in },
               saveIntake: (IntakeLedger) throws -> Void) throws {
        guard !context.hasChanges, document.version == 1 else { throw LifeCloudDocument.Failure.unavailable }
        let nextLedger = try document.applyingIntake(to: ledger)
        let pins = try document.values("pin", as: Bool.self).keys
        let records = try document.values("meal", as: MealRecord.self)
        guard records.allSatisfy({ $0.key == $0.value.id && $0.value.isValid && $0.value.importedHealthID == nil }) else {
            throw LifeCloudDocument.Failure.invalid
        }
        do {
            try AppOwnedBackup.stageLifeHabits(document, previous: previous, context: context)
            try meals.applyCloudRecords(records)
            didCommit(.meals)
            if nextLedger != ledger { try saveIntake(nextLedger) }
            didCommit(.intake)
            if context.hasChanges { try context.save() }
            let pinned = pins.map(\.uuidString).sorted().joined(separator: ",")
            if pinned != (defaults.string(forKey: LifeJournalPins.key) ?? "") {
                defaults.set(pinned, forKey: LifeJournalPins.key)
            }
        } catch {
            if context.hasChanges { context.rollback() }
            throw error
        }
    }
}
