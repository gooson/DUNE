import Foundation
import CryptoKit
import Observation

/// Local-first paired-device plan. Atomic file writes precede UI publication and transport.
@Observable
@MainActor
final class WeeklyWorkoutPlanStore {
    static let shared = WeeklyWorkoutPlanStore()
    enum Failure: Error { case unreadableStore, oversized, missingEntry, staleAdjustment, emptyCompletion, dayHasWorkouts }

    private(set) var plan = WeeklyWorkoutPlan()
    private(set) var errorMessage: String?
    var isReadable: Bool { !readFailed }
    @ObservationIgnored var didChange: ((Data) -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var readFailed = false

    private struct Document: Codable { let plan: WeeklyWorkoutPlan }
    private struct LegacyProjection: Codable { let assignments: [String: UUID] }

    init(defaults: UserDefaults = .standard, fileURL: URL? = nil) {
        self.defaults = defaults
        let isUITest = ProcessInfo.processInfo.arguments.contains("--uitesting")
            || ProcessInfo.processInfo.arguments.contains("--uitesting-watch")
        self.fileURL = fileURL ?? URL.applicationSupportDirectory
            .appending(path: isUITest ? "WorkoutPlansUITest" : "WorkoutPlans", directoryHint: .isDirectory)
            .appending(path: "weekly-workout-plan.json")
        do {
            if fileURL == nil, isUITest,
               ProcessInfo.processInfo.arguments.contains("--ui-reset-weekly-workout-plan") {
                if FileManager.default.fileExists(atPath: self.fileURL.path) { try FileManager.default.removeItem(at: self.fileURL) }
                defaults.removeObject(forKey: WeeklyWorkoutPlan.storageKey)
            }
            if FileManager.default.fileExists(atPath: self.fileURL.path) {
                let bytes = try Data(contentsOf: self.fileURL)
                guard bytes.count <= 2_000_000 else { throw Failure.oversized }
                let document = try JSONDecoder().decode(Document.self, from: bytes)
                plan = document.plan
            } else if let legacy = defaults.data(forKey: WeeklyWorkoutPlan.storageKey), !legacy.isEmpty {
                guard legacy.count <= 1_000_000 else { throw Failure.oversized }
                plan = try JSONDecoder().decode(WeeklyWorkoutPlan.self, from: legacy)
            }
            // Publish the durable source to the legacy projection on every successful reopen.
            defaults.set(try JSONEncoder().encode(LegacyProjection(assignments: plan.assignments)), forKey: WeeklyWorkoutPlan.storageKey)
        } catch {
            readFailed = true
            errorMessage = String(localized: "The workout plan could not be loaded.")
        }
    }

    func encodedPlan() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(plan)
        guard data.count <= 1_000_000 else { throw Failure.oversized }
        return data
    }

    @discardableResult
    func add(_ routine: WorkoutMenuRoutine, on date: Date) throws -> UUID {
        var next = plan
        removeRestEntries(on: date, from: &next)
        let entry = WeeklyWorkoutPlan.Entry(dayKey: WeeklyWorkoutPlan.dayKey(date, calendar: .current), routine: routine)
        next.put(entry)
        try commit(next)
        return entry.id
    }

    func assignTemplate(_ id: UUID?, on date: Date) throws {
        var next = plan
        if id != nil { removeRestEntries(on: date, from: &next) }
        if let id { next.put(.init(dayKey: WeeklyWorkoutPlan.dayKey(date, calendar: .current), templateID: id)) }
        else { next.assign(nil, to: date) }
        try commit(next)
    }

    func remove(_ entryID: UUID) throws {
        guard var entry = plan.entries.first(where: { $0.id == entryID && !$0.isDeleted }) else { throw Failure.missingEntry }
        entry.isDeleted = true
        var next = plan
        next.put(entry)
        try commit(next)
    }

    func setRestDay(_ rest: Bool, on date: Date) throws {
        var next = plan
        if rest && next.isRestDay(on: date) { return }
        guard !rest || !next.items(on: date).contains(where: { !$0.isRestDay }) else { throw Failure.dayHasWorkouts }
        for var entry in next.items(on: date) where entry.isRestDay {
            entry.isDeleted = true
            next.put(entry)
        }
        if rest {
            next.put(.init(dayKey: WeeklyWorkoutPlan.dayKey(date, calendar: .current), isRestDay: true))
        }
        try commit(next)
    }

    func chooseRoutine(_ routine: WorkoutMenuRoutine, for entryID: UUID) throws {
        guard var entry = plan.entries.first(where: { $0.id == entryID && !$0.isDeleted && !$0.isRestDay && !$0.isCompleted && $0.routine != nil }) else { throw Failure.missingEntry }
        guard entry.routine != routine else { return }
        entry.routine = routine
        var next = plan
        next.put(entry)
        try commit(next)
    }

    /// Call only after saving the corresponding actual records, never on Start or End taps.
    func complete(_ entryID: UUID, recordIDs: [UUID]) throws {
        guard !recordIDs.isEmpty else { throw Failure.emptyCompletion }
        guard var entry = plan.entries.first(where: { $0.id == entryID && !$0.isDeleted && !$0.isRestDay }) else { throw Failure.missingEntry }
        let ids = Array(Set(entry.completedRecordIDs + recordIDs)).sorted { $0.uuidString < $1.uuidString }
        guard ids != entry.completedRecordIDs else { return }
        entry.completedRecordIDs = ids
        var next = plan
        next.put(entry)
        try commit(next)
    }

    /// First measured input establishes a baseline. Only a later changed recommendation alerts.
    func updateRecommendation(for entryID: UUID, proposed: WorkoutMenuRoutine?, evaluatedAt: Date) throws {
        guard evaluatedAt.timeIntervalSince1970.isFinite, evaluatedAt <= Date(),
              let entry = plan.entries.first(where: { $0.id == entryID && !$0.isDeleted && !$0.isCompleted }),
              let routine = entry.routine else { return }
        let key = entryID.uuidString
        let old = plan.recommendations[key]
        guard old == nil || evaluatedAt > old!.evaluatedAt else { return }
        var next = plan
        next.recommendations[key] = WorkoutPlanRecommendation(proposedRoutine: proposed, evaluatedAt: evaluatedAt)
        if old?.proposedRoutine != proposed {
            for index in next.adjustments.indices where next.adjustments[index].entryID == entryID && next.adjustments[index].resolution == .pending {
                next.adjustments[index].resolution = .superseded
                next.adjustments[index].updatedAt = evaluatedAt
            }
            if old?.proposedRoutine != nil, let proposed, proposed != routine {
                let expiry = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: evaluatedAt)) ?? evaluatedAt.addingTimeInterval(86_400)
                next.adjustments.append(.init(id: UUID(), entryID: entryID, baseRevision: entry.revision,
                    originalRoutine: routine, proposedRoutine: proposed, evaluatedAt: evaluatedAt,
                    expiresAt: expiry, updatedAt: evaluatedAt))
            }
        }
        try commit(next)
    }

    func resolveAdjustment(_ id: UUID, accept: Bool, now: Date = .now) throws {
        guard let index = plan.adjustments.firstIndex(where: { $0.id == id }),
              plan.adjustments[index].isActionable(in: plan, now: now) else { throw Failure.staleAdjustment }
        var next = plan
        let adjustment = next.adjustments[index]
        if accept, var entry = next.entries.first(where: { $0.id == adjustment.entryID }) {
            entry.routine = adjustment.proposedRoutine
            next.put(entry, now: now)
        }
        next.adjustments[index].resolution = accept ? .accepted : .kept
        next.adjustments[index].updatedAt = now
        try commit(next)
    }

    func merge(_ data: Data) throws {
        guard data.count <= 1_000_000 else { throw Failure.oversized }
        let incoming = try JSONDecoder().decode(WeeklyWorkoutPlan.self, from: data)
        var next = plan
        try next.merge(incoming)
        guard next != plan else { return }
        try commit(next)
    }

    private func removeRestEntries(on date: Date, from next: inout WeeklyWorkoutPlan) {
        for var entry in next.items(on: date) where entry.isRestDay {
            entry.isDeleted = true
            next.put(entry)
        }
    }

    private func commit(_ next: WeeklyWorkoutPlan) throws {
        guard !readFailed else { throw Failure.unreadableStore }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let projection = try encoder.encode(next)
            guard projection.count <= 1_000_000 else { throw Failure.oversized }
            // Exercise decoder validation before persisting locally-created or merged state.
            _ = try JSONDecoder().decode(WeeklyWorkoutPlan.self, from: projection)
            let bytes = try encoder.encode(Document(plan: next))
            let legacyProjection = try encoder.encode(LegacyProjection(assignments: next.assignments))
            guard bytes.count <= 2_000_000 else { throw Failure.oversized }
            var folder = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // This internal snapshot contains measured recommendation times and actual record links.
            // Keep its backup eligibility aligned with HealthStoreBackupPolicy, without touching App Support.
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try folder.setResourceValues(attributes)
            try bytes.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            plan = next
            defaults.set(legacyProjection, forKey: WeeklyWorkoutPlan.storageKey)
            errorMessage = nil
            didChange?(projection)
        } catch {
            errorMessage = String(localized: "The workout plan could not be saved.")
            throw error
        }
    }
}

/// Large histories use WC file transfer rather than exceeding message dictionary limits.
enum WorkoutPlanTransferFile {
    static let metadataKey = "weeklyWorkoutPlanFile"
    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    static func prepare(_ data: Data, digest: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "dune-plan-transfer-" + digest + "-" + UUID().uuidString + ".json")
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }
    static func cleanup(_ url: URL) {
        guard url.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL,
              url.lastPathComponent.hasPrefix("dune-plan-transfer-") else { return }
        // The OS has finished using this owned staging file; a failed cleanup is harmless.
        try? FileManager.default.removeItem(at: url)
    }
}

/// Large exercise snapshots use an owned file; the context digest names the latest version.
enum WatchExerciseLibraryTransferFile {
    static let metadataKey = "exerciseLibraryFile"
    static func digest(_ data: Data) -> String { WorkoutPlanTransferFile.digest(data) }
    static func prepare(_ data: Data, digest: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "dune-library-transfer-" + digest + "-" + UUID().uuidString + ".json")
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }
    static func cleanup(_ url: URL) {
        guard url.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL,
              url.lastPathComponent.hasPrefix("dune-library-transfer-") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

/// One bounded, protected snapshot lets Watch show notes after an offline relaunch.
enum WatchExerciseLibraryTransferCache {
    static let maximumBytes = 1_000_000
    private static let fileName = "dune-exercise-library-cache.json"

    static func defaultDirectory() -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    static func save(_ data: Data, digest: String, in directory: URL = defaultDirectory()) throws {
        guard data.count <= maximumBytes,
              WatchExerciseLibraryTransferFile.digest(data) == digest else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: fileName),
                       options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func load(digest: String, from directory: URL = defaultDirectory()) -> Data? {
        let url = directory.appending(path: fileName)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= maximumBytes,
              let data = try? Data(contentsOf: url),
              data.count <= maximumBytes,
              WatchExerciseLibraryTransferFile.digest(data) == digest else { return nil }
        return data
    }
}
