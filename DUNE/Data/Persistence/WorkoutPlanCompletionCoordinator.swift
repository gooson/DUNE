import Foundation
import Observation

@Observable
@MainActor
final class WorkoutPlanCompletionCoordinator {
    static let shared = WorkoutPlanCompletionCoordinator()

    private(set) var pending: [UUID: [UUID]] = [:]
    var errorMessage: String?
    @ObservationIgnored private let store: WeeklyWorkoutPlanStore
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var cannotReadPending = false

    private struct PendingLink: Codable {
        let entryID: UUID
        let recordIDs: [UUID]
    }

    init(store: WeeklyWorkoutPlanStore = .shared, fileURL: URL? = nil) {
        self.store = store
        let args = ProcessInfo.processInfo.arguments
        let isUITest = args.contains("--uitesting") || args.contains("--uitesting-watch")
        self.fileURL = fileURL ?? URL.applicationSupportDirectory
            .appending(path: isUITest ? "WorkoutPlansUITest" : "WorkoutPlans", directoryHint: .isDirectory)
            .appending(path: "pending-completions.json")
        do {
            if fileURL == nil, isUITest, args.contains("--ui-reset-weekly-workout-plan"),
               FileManager.default.fileExists(atPath: self.fileURL.path) {
                try FileManager.default.removeItem(at: self.fileURL)
            }
            if FileManager.default.fileExists(atPath: self.fileURL.path) {
                let data = try Data(contentsOf: self.fileURL)
                guard data.count <= 100_000 else { throw CocoaError(.fileReadTooLarge) }
                let links = try JSONDecoder().decode([PendingLink].self, from: data)
                guard links.count <= 128,
                      Set(links.map(\.entryID)).count == links.count,
                      links.allSatisfy({ !$0.recordIDs.isEmpty && $0.recordIDs.count <= 100
                          && Set($0.recordIDs).count == $0.recordIDs.count }) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                pending = Dictionary(uniqueKeysWithValues: links.map { ($0.entryID, $0.recordIDs) })
            }
        } catch {
            cannotReadPending = true
            errorMessage = String(localized: "Saved workout links could not be loaded. The pending file was preserved.")
        }
        if !cannotReadPending, !pending.isEmpty { retry() }
    }

    func submit(entryID: UUID, recordIDs: [UUID]) {
        guard !recordIDs.isEmpty else { return }
        guard !cannotReadPending else { return }
        let merged = Array(Set((pending[entryID] ?? []) + recordIDs)).sorted { $0.uuidString < $1.uuidString }
        guard merged.count <= 100, pending[entryID] != nil || pending.count < 128 else {
            errorMessage = String(localized: "Too many saved workout links are waiting to update the plan.")
            return
        }
        pending[entryID] = merged
        do { try persist() }
        catch {
            errorMessage = String(localized: "Workout saved, but its plan link could not be kept for retry.")
        }
        retry()
    }

    func retry() {
        guard !cannotReadPending else { return }
        guard !pending.isEmpty else { return }
        let beforeRetry = pending
        var unresolvedMessage: String?
        for (entryID, recordIDs) in pending {
            do {
                try store.complete(entryID, recordIDs: recordIDs)
                pending.removeValue(forKey: entryID)
            } catch WeeklyWorkoutPlanStore.Failure.missingEntry {
                if store.plan.entries.contains(where: { $0.id == entryID && $0.isDeleted }) {
                    pending.removeValue(forKey: entryID)
                    unresolvedMessage = String(localized: "Workout saved, but its planned session was removed.")
                } else {
                    unresolvedMessage = String(localized: "Workout saved, but its planned session is unavailable. Retry the plan update.")
                }
            } catch {
                unresolvedMessage = String(localized: "Workout saved, but the plan could not be updated. Retry the plan update.")
            }
        }
        do { try persist() }
        catch {
            pending = beforeRetry
            errorMessage = String(localized: "Workout saved, but its plan link could not be kept for retry.")
            return
        }
        errorMessage = unresolvedMessage
    }

    private func persist() throws {
        let links = pending.map { PendingLink(entryID: $0.key, recordIDs: $0.value) }
            .sorted { $0.entryID.uuidString < $1.entryID.uuidString }
        let data = try JSONEncoder().encode(links)
        guard data.count <= 100_000 else { throw CocoaError(.fileWriteOutOfSpace) }
        var folder = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

struct WorkoutTemplatePlanLink {
    struct Completion: Equatable {
        let entryID: UUID
        let recordIDs: [UUID]
    }

    private var entryByConfigID: [UUID: UUID] = [:]
    private var recordsByConfigID: [UUID: [UUID]] = [:]

    mutating func register(configID: UUID, entryID: UUID) {
        entryByConfigID[configID] = entryID
        recordsByConfigID[configID] = []
    }

    mutating func saved(configID: UUID, recordID: UUID, isLast: Bool) -> Completion? {
        guard let entryID = entryByConfigID[configID] else { return nil }
        var ids = recordsByConfigID[configID] ?? []
        if !ids.contains(recordID) { ids.append(recordID) }
        recordsByConfigID[configID] = ids
        guard isLast else { return nil }
        forget(configID: configID)
        return Completion(entryID: entryID, recordIDs: ids)
    }

    mutating func forget(configID: UUID) {
        entryByConfigID.removeValue(forKey: configID)
        recordsByConfigID.removeValue(forKey: configID)
    }

    mutating func forgetAll() {
        entryByConfigID.removeAll()
        recordsByConfigID.removeAll()
    }
}
