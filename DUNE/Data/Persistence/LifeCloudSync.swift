import CloudKit
import CryptoKit
import Foundation
import os
import SwiftData

protocol LifeCloudExchanging: Sendable {
    func account() async throws -> Data
    func read(knownTag: String?) async throws -> (LifeCloudDocument, String?)?
    func save(_ document: LifeCloudDocument, owner: Data) async throws -> String?
}

/// One private asset permits an atomic compare-and-swap across linked habits and
/// logs. The record contains no queryable personal fields or health identifiers.
private actor LifeCloudTransport: LifeCloudExchanging {
    private let container = CKContainer(identifier: "iCloud.com.raftel.dailve")
    private let id = CKRecord.ID(recordName: "life-v1")
    private var fetched: CKRecord?
    private static let limit = 32 * 1024 * 1024

    func account() async throws -> Data {
        let user = try await container.userRecordID()
        return Data(SHA256.hash(data: Data(user.recordName.utf8)))
    }

    func read(knownTag: String?) async throws -> (LifeCloudDocument, String?)? {
        let db = container.privateCloudDatabase
        fetched = nil
        let record: CKRecord
        do {
            if let knownTag {
                let results = try await db.records(for: [id], desiredKeys: [])
                if try results[id]?.get().recordChangeTag == knownTag { return nil }
            }
            record = try await db.record(for: id)
        } catch let error as CKError where error.code == .unknownItem {
            return (LifeCloudDocument(), nil)
        }
        guard record.recordType == "DUNELife", let asset = record["journal"] as? CKAsset,
              let url = asset.fileURL, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= Self.limit else { throw LifeCloudDocument.Failure.invalid }
        let document = try PropertyListDecoder().decode(LifeCloudDocument.self, from: Data(contentsOf: url))
        guard document.version == 1 else { throw LifeCloudDocument.Failure.invalid }
        fetched = record
        return (document, record.recordChangeTag)
    }

    func save(_ document: LifeCloudDocument, owner: Data) async throws -> String? {
        let data = try PropertyListEncoder().encode(document)
        guard data.count <= Self.limit else { throw LifeCloudDocument.Failure.invalid }
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        let record = fetched ?? CKRecord(recordType: "DUNELife", recordID: id)
        record["journal"] = CKAsset(fileURL: file)
        guard try await account() == owner, LifeCloudSync.isEnabled else {
            throw LifeCloudDocument.Failure.accountChanged
        }
        try Task.checkCancellation()
        let result = try await container.privateCloudDatabase.modifyRecords(
            saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true
        )
        guard let saved = try result.saveResults[id]?.get() else { throw LifeCloudDocument.Failure.unavailable }
        return saved.recordChangeTag
    }
}

@MainActor
final class LifeCloudSync {
    static let shared = LifeCloudSync()
    nonisolated static let recordsChanged = Notification.Name("dune.life.recordsChanged")
    nonisolated static var isEnabled: Bool {
        let process = ProcessInfo.processInfo
        return isEnabled(in: .standard)
            && UserDefaults.standard.bool(forKey: CloudSyncPreferenceStore.consentKey)
            && process.environment["XCTestConfigurationFilePath"] == nil
            && !process.arguments.contains("--uitesting") && !process.arguments.contains("--ui-test-intake")
            && Bundle.main.object(forInfoDictionaryKey: "DUNECodeSigningAllowed") as? String != "NO"
    }

    nonisolated static func isEnabled(in defaults: UserDefaults) -> Bool {
        CloudSyncPreferenceStore.isEnabled(in: defaults)
    }

    struct Checkpoint: Codable {
        var owner: Data
        var tag: String?
        var base: [String: Data] = [:]

        func check(_ account: Data) throws {
            guard owner == account else { throw LifeCloudDocument.Failure.accountChanged }
        }
    }

    private var running: Task<Bool, Never>?
    private let checkpointURL: URL

    init(checkpointURL: URL = URL.applicationSupportDirectory.appending(path: "LifeSync/state.plist")) {
        self.checkpointURL = checkpointURL
    }

    private func checkpoint(for account: Data) throws -> Checkpoint {
        do {
            let data = try Data(contentsOf: checkpointURL)
            let existing = try PropertyListDecoder().decode(Checkpoint.self, from: data)
            try existing.check(account)
            return existing
        } catch CocoaError.fileReadNoSuchFile {
            let initial = Checkpoint(owner: account)
            try persist(initial)
            return initial
        }
    }

    private func persist(_ checkpoint: Checkpoint) throws {
        var folder = checkpointURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try PropertyListEncoder().encode(checkpoint).write(
            to: checkpointURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    func stop() {
        running?.cancel()
    }

    @discardableResult
    func synchronize(in context: ModelContext) async -> Bool {
        guard Self.isEnabled else { return false }
        if let running { return await running.value }
        let task = Task {
            defer { running = nil }
            do {
                let intake = IntakePhoneStore.shared
                try await exchange(
                    transport: LifeCloudTransport(),
                    local: LifeCloudStore(container: context.container, meals: .shared, defaults: .standard),
                    readIntake: { Self.isEnabled && intake.allowsConnectivity ? intake.badgeEvidenceLedger : nil },
                    saveIntake: intake.applyCloudLedger
                )
                return true
            } catch {
                if !Task.isCancelled && Self.isEnabled {
                    AppLogger.data.error("Life sync incomplete. Pending records remain on this device.")
                }
                return false
            }
        }
        running = task
        return await task.value
    }

    func exchange(transport: any LifeCloudExchanging, local: LifeCloudStore,
                  readIntake: () -> IntakeLedger?, saveIntake: (IntakeLedger) throws -> Void) async throws {
        let state = try checkpoint(for: await transport.account())
        func readLocal() throws -> (IntakeLedger, LifeCloudDocument) {
            try Task.checkCancellation()
            guard let ledger = readIntake() else {
                throw LifeCloudDocument.Failure.unavailable
            }
            return (ledger, try local.capture(ledger: ledger))
        }
        var response = try await transport.read(knownTag: state.tag)
        try state.check(await transport.account())
        if response == nil {
            let (_, current) = try readLocal()
            if state.base.filter({ $0.value != LifeCloudDocument.tombstone }) == current.fingerprints { return }
            response = try await transport.read(knownTag: nil)
            try state.check(await transport.account())
        }
        guard let (remote, tag) = response, tag != nil || state.tag == nil else {
            throw LifeCloudDocument.Failure.unavailable
        }
        let (initialLedger, snapshot) = try readLocal()
        var ledger = initialLedger
        let result = try remote.reconcile(local: snapshot, base: state.base)
        let merged = result.upload
        var savedTag = tag
        if merged != remote {
            savedTag = try await transport.save(merged, owner: state.owner)
            try state.check(await transport.account())
            let (latest, current) = try readLocal()
            ledger = latest
            guard current == snapshot else {
                // Track only the edits actually sent. Incoming rows have not yet been
                // installed, so their absence must not be interpreted as deletion.
                var partial = state
                partial.tag = nil
                let fingerprints = snapshot.fingerprints
                for key in Set(state.base.keys).union(snapshot.rows.keys) {
                    guard !result.conflicts.contains(key), merged.rows[key] == (snapshot.rows[key] ?? Data()) else { continue }
                    partial.base[key] = fingerprints[key] ?? LifeCloudDocument.tombstone
                }
                try persist(partial)
                throw LifeCloudDocument.Failure.changedDuringSync
            }
        }
        let base = result.checkpoint(previous: state.base)
        let missingDeletion = result.download.rows.contains { key, data in
            key.hasPrefix("intake/") && data.isEmpty && state.base[key] != LifeCloudDocument.tombstone
        }
        if missingDeletion || result.download.rows.filter({ !$0.value.isEmpty }) != snapshot.rows {
            var committed = Set<LifeCloudStore.CommittedStore>()
            do {
                try local.apply(result.download, previous: snapshot, ledger: ledger,
                                didCommit: { committed.insert($0) }, saveIntake: saveIntake)
            } catch {
                // A retry must compare already committed stores against their new baseline.
                if !committed.isEmpty {
                    var partial = state
                    partial.tag = nil
                    for (key, value) in base where committed.contains(where: { key.hasPrefix($0.rawValue) }) {
                        partial.base[key] = value
                    }
                    try persist(partial)
                }
                throw error
            }
        }
        try persist(Checkpoint(owner: state.owner, tag: result.conflicts.isEmpty ? savedTag : nil, base: base))
        if !result.conflicts.isEmpty { throw LifeCloudDocument.Failure.conflict }
    }
}
