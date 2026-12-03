import Foundation
import Testing
@testable import DUNE

@Suite("Workout plan completion retry")
@MainActor
struct WorkoutPlanCompletionCoordinatorTests {
    @Test("Two saved record links survive a failed plan write and complete after relaunch")
    func pendingLinksSurviveRelaunch() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "completion-retry-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = try #require(UserDefaults(suiteName: "completion-retry-\(UUID().uuidString)"))
        let planFolder = root.appending(path: "plan")
        let movedPlanFolder = root.appending(path: "plan-backup")
        let pendingFile = root.appending(path: "pending/pending-completions.json")
        let store = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: planFolder.appending(path: "plan.json"))
        let first = try store.add(.stair20, on: .now)
        let second = try store.add(.run15, on: .now)
        let firstRecord = UUID()
        let secondRecord = UUID()

        try FileManager.default.moveItem(at: planFolder, to: movedPlanFolder)
        try Data([1]).write(to: planFolder)
        let coordinator = WorkoutPlanCompletionCoordinator(store: store, fileURL: pendingFile)
        coordinator.submit(entryID: first, recordIDs: [firstRecord])
        coordinator.submit(entryID: second, recordIDs: [secondRecord])
        #expect(coordinator.pending.count == 2)
        #expect(coordinator.errorMessage != nil)
        #expect(FileManager.default.fileExists(atPath: pendingFile.path))
        let legacy = try #require(defaults.data(forKey: WeeklyWorkoutPlan.storageKey))
        #expect(!String(decoding: legacy, as: UTF8.self).contains(firstRecord.uuidString))
        #expect(!String(decoding: legacy, as: UTF8.self).contains(secondRecord.uuidString))
        #if os(iOS)
        #expect(try pendingFile.deletingLastPathComponent()
            .resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #endif

        let reopened = WorkoutPlanCompletionCoordinator(store: store, fileURL: pendingFile)
        #expect(reopened.pending.count == 2)
        try FileManager.default.removeItem(at: planFolder)
        try FileManager.default.moveItem(at: movedPlanFolder, to: planFolder)
        reopened.retry()
        #expect(reopened.pending.isEmpty)
        #expect(reopened.errorMessage == nil)
        #expect(store.plan.entries.first(where: { $0.id == first })?.completedRecordIDs == [firstRecord])
        #expect(store.plan.entries.first(where: { $0.id == second })?.completedRecordIDs == [secondRecord])
        #expect(WorkoutPlanCompletionCoordinator(store: store, fileURL: pendingFile).pending.isEmpty)
    }

    @Test("A deleted planned session is reported and does not block another saved link")
    func deletedEntryIsDistinguished() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "completion-stale-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let defaults = try #require(UserDefaults(suiteName: "completion-stale-\(UUID().uuidString)"))
        let store = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: root.appending(path: "plan/plan.json"))
        let removed = try store.add(.walk5, on: .now)
        let active = try store.add(.run15, on: .now)
        try store.remove(removed)

        let coordinator = WorkoutPlanCompletionCoordinator(store: store,
            fileURL: root.appending(path: "pending/pending-completions.json"))
        coordinator.submit(entryID: removed, recordIDs: [UUID()])
        #expect(coordinator.errorMessage == String(localized: "Workout saved, but its planned session was removed."))
        coordinator.submit(entryID: active, recordIDs: [UUID()])
        #expect(coordinator.pending.isEmpty)
        #expect(store.plan.entries.first(where: { $0.id == active })?.isCompleted == true)
        #expect(store.plan.entries.first(where: { $0.id == removed })?.isDeleted == true)
    }
}
