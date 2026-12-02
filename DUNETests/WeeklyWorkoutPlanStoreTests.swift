import Foundation
import Testing
@testable import DUNE

@Suite("Weekly workout plan durability and pairing")
@MainActor
struct WeeklyWorkoutPlanStoreTests {
    private func fixture() throws -> (WeeklyWorkoutPlanStore, UserDefaults, URL) {
        let defaults = try #require(UserDefaults(suiteName: "plan-test-" + UUID().uuidString))
        let root = FileManager.default.temporaryDirectory.appending(path: "plan-test-" + UUID().uuidString)
        return (WeeklyWorkoutPlanStore(defaults: defaults, fileURL: root.appending(path: "plan.json")), defaults, root)
    }

    @Test("Legacy identities remain stable on both devices and import only once")
    func legacyImport() throws {
        let (_, defaults, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let key = WeeklyWorkoutPlan.dayKey(date, calendar: .current)
        let template = UUID()
        let bytes = try JSONSerialization.data(withJSONObject: ["assignments": [key: template.uuidString]])
        defaults.set(bytes, forKey: WeeklyWorkoutPlan.storageKey)
        let first = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: root.appending(path: "plan.json"))
        let firstID = try #require(first.plan.items(on: date).first?.id)
        let raw = try JSONDecoder().decode(WeeklyWorkoutPlan.self, from: bytes)
        #expect(raw.items(on: date).first?.id == firstID)
        try first.remove(firstID)
        defaults.set(bytes, forKey: WeeklyWorkoutPlan.storageKey)
        let reopened = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: root.appending(path: "plan.json"))
        #expect(reopened.plan.items(on: date).isEmpty)
    }

    @Test("Duplicate routine and template assignments remain distinct sessions")
    func multipleSessions() throws {
        let (store, _, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let first = try store.add(.stair20, on: date)
        let second = try store.add(.stair20, on: date)
        let template = UUID()
        try store.assignTemplate(template, on: date)
        try store.assignTemplate(template, on: date)
        #expect(first != second)
        #expect(store.plan.items(on: date).count == 4)
        let actual = UUID()
        try store.complete(first, recordIDs: [actual])
        try store.complete(first, recordIDs: [actual])
        #expect(store.plan.items(on: date).filter(\.isCompleted).count == 1)
        #expect(store.plan.items(on: date).first(where: { $0.id == first })?.completedRecordIDs == [actual])
    }

    @Test("Rest must be explicit and cannot discard assigned work")
    func restProtection() throws {
        let (store, _, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        #expect(!store.plan.isRestDay(on: date))
        try store.setRestDay(true, on: date)
        #expect(store.plan.isRestDay(on: date))
        let id = try store.add(.walk5, on: date)
        #expect(!store.plan.isRestDay(on: date))
        #expect(throws: WeeklyWorkoutPlanStore.Failure.self) { try store.setRestDay(true, on: date) }
        #expect(store.plan.items(on: date).map(\.id) == [id])
        #expect(throws: WeeklyWorkoutPlanStore.Failure.self) { try store.complete(id, recordIDs: []) }
    }

    @Test("Offline edits and repeated completion snapshots converge without resurrection")
    func offlineMerge() throws {
        let (phone, _, phoneRoot) = try fixture()
        let (watch, _, watchRoot) = try fixture()
        defer { try? FileManager.default.removeItem(at: phoneRoot); try? FileManager.default.removeItem(at: watchRoot) }
        let date = Date()
        let first = try phone.add(.run15, on: date)
        try watch.merge(phone.encodedPlan())
        let second = try phone.add(.stair25, on: date)
        let actual = UUID()
        try watch.complete(first, recordIDs: [actual])
        try phone.merge(watch.encodedPlan())
        try watch.merge(phone.encodedPlan())
        #expect(phone.plan == watch.plan)
        #expect(phone.plan.items(on: date).count == 2)
        try phone.remove(second)
        try watch.chooseRoutine(.walk5, for: second)
        try phone.merge(watch.encodedPlan())
        try watch.merge(phone.encodedPlan())
        #expect(phone.plan == watch.plan)
        #expect(phone.plan.items(on: date).map(\.id) == [first])
    }

    @Test("First measurement is reviewable; only changed later recommendations alert once")
    func recommendationLifecycle() throws {
        let (store, _, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let id = try store.add(.run60, on: date)
        try store.updateRecommendation(for: id, proposed: .run60, evaluatedAt: date.addingTimeInterval(-60))
        #expect(store.plan.recommendation(for: id)?.proposedRoutine == .run60)
        #expect(store.plan.adjustments.isEmpty)
        try store.updateRecommendation(for: id, proposed: .run40, evaluatedAt: date.addingTimeInterval(-30))
        let adjustment = try #require(store.plan.adjustments.first)
        #expect(adjustment.isActionable(in: store.plan, now: date))
        try store.updateRecommendation(for: id, proposed: .run40, evaluatedAt: date.addingTimeInterval(-10))
        #expect(store.plan.adjustments.count == 1)
        try store.resolveAdjustment(adjustment.id, accept: false, now: date)
        #expect(!store.plan.adjustments[0].isActionable(in: store.plan, now: date))
        #expect(store.plan.items(on: date).first?.routine == .run60)
        #expect(throws: WeeklyWorkoutPlanStore.Failure.self) { try store.resolveAdjustment(adjustment.id, accept: true, now: date) }
    }

    @Test("Completed plan invalidates stale notification and cannot change its prescription")
    func staleNotification() throws {
        let (store, _, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let id = try store.add(.stair25, on: date)
        try store.updateRecommendation(for: id, proposed: .stair25, evaluatedAt: date.addingTimeInterval(-60))
        try store.updateRecommendation(for: id, proposed: .stair20, evaluatedAt: date.addingTimeInterval(-30))
        let adjustment = try #require(store.plan.adjustments.first)
        try store.complete(id, recordIDs: [UUID()])
        #expect(!adjustment.isActionable(in: store.plan, now: date))
        #expect(throws: WeeklyWorkoutPlanStore.Failure.self) { try store.resolveAdjustment(adjustment.id, accept: true) }
    }

    @Test("Failed atomic save does not publish or replace the prior plan")
    func saveFailure() throws {
        let (_, defaults, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let obstacle = root.appending(path: "file-not-directory")
        try Data([1]).write(to: obstacle)
        let store = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: obstacle.appending(path: "plan.json"))
        var published = false
        store.didChange = { _ in published = true }
        #expect(throws: (any Error).self) { try store.add(.run15, on: .now) }
        #expect(!published)
        #expect(store.plan.entries.isEmpty)
        #expect(store.errorMessage != nil)
    }

    @Test("Corrupt durable input is preserved and blocks silent replacement")
    func corruptInput() throws {
        let (_, defaults, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let path = root.appending(path: "plan.json")
        let corrupt = Data([0xff, 0x00])
        try corrupt.write(to: path)
        let store = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: path)
        #expect(throws: WeeklyWorkoutPlanStore.Failure.self) { try store.add(.run15, on: .now) }
        #expect(try Data(contentsOf: path) == corrupt)
    }
    @Test("Paired readiness and actual IDs stay out of the legacy defaults projection")
    func minimalLegacyProjection() throws {
        let (store, defaults, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let id = try store.add(.run60, on: date)
        let template = UUID()
        try store.assignTemplate(template, on: date)
        try store.updateRecommendation(for: id, proposed: .run40, evaluatedAt: date.addingTimeInterval(-1))
        let actual = UUID()
        try store.complete(id, recordIDs: [actual])
        let projection = try #require(defaults.data(forKey: WeeklyWorkoutPlan.storageKey))
        let json = try #require(JSONSerialization.jsonObject(with: projection) as? [String: Any])
        #expect(Set(json.keys) == ["assignments"])
        #expect(!String(decoding: projection, as: UTF8.self).contains(actual.uuidString))
        #expect(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let reopened = WeeklyWorkoutPlanStore(defaults: defaults, fileURL: root.appending(path: "plan.json"))
        #expect(reopened.plan.items(on: date).count == 2)
        #expect(reopened.plan.recommendation(for: id)?.proposedRoutine == .run40)
        #expect(reopened.plan.items(on: date).first(where: { $0.id == id })?.completedRecordIDs == [actual])
    }

    @Test("Concurrent rest and workout edits preserve the workout and converge")
    func concurrentRest() throws {
        let (phone, _, a) = try fixture()
        let (watch, _, b) = try fixture()
        defer { try? FileManager.default.removeItem(at: a); try? FileManager.default.removeItem(at: b) }
        let date = Date()
        try phone.setRestDay(true, on: date)
        let id = try watch.add(.walk5, on: date)
        let oldRest = try phone.encodedPlan()
        try phone.merge(watch.encodedPlan())
        try watch.merge(oldRest)
        #expect(phone.plan == watch.plan)
        #expect(phone.plan.items(on: date).map(\.id) == [id])
        #expect(!phone.plan.isRestDay(on: date))
    }

    @Test("Accepting an exact recommendation updates only its linked session")
    func acceptExactSession() throws {
        let (store, _, root) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let date = Date()
        let first = try store.add(.stair25, on: date)
        let second = try store.add(.stair25, on: date)
        for id in [first, second] {
            try store.updateRecommendation(for: id, proposed: .stair25, evaluatedAt: date.addingTimeInterval(-60))
            try store.updateRecommendation(for: id, proposed: .stair20, evaluatedAt: date.addingTimeInterval(-30))
        }
        let adjustment = try #require(store.plan.adjustments.first(where: { $0.entryID == first }))
        try store.resolveAdjustment(adjustment.id, accept: true, now: date)
        #expect(store.plan.items(on: date).first(where: { $0.id == first })?.routine == .stair20)
        #expect(store.plan.items(on: date).first(where: { $0.id == second })?.routine == .stair25)
        #expect(store.plan.adjustments.filter { $0.isActionable(in: store.plan, now: date) }.count == 1)
    }

    private func concurrentChoiceFixture() throws -> (phone: WeeklyWorkoutPlanStore, watch: WeeklyWorkoutPlanStore,
                                                       entryID: UUID, adjustmentID: UUID, roots: [URL]) {
        let (phone, _, phoneRoot) = try fixture()
        let (watch, _, watchRoot) = try fixture()
        let date = Date()
        var seed = WeeklyWorkoutPlan()
        let id = UUID()
        seed.put(.init(id: id, dayKey: WeeklyWorkoutPlan.dayKey(date, calendar: .current), routine: .stair25),
                 now: date.addingTimeInterval(-200))
        let entry = try #require(seed.entries.first)
        let adjustmentID = UUID()
        seed.adjustments.append(.init(id: adjustmentID, entryID: id, baseRevision: entry.revision,
            originalRoutine: .stair25, proposedRoutine: .stair20, evaluatedAt: date.addingTimeInterval(-120),
            expiresAt: date.addingTimeInterval(3600), updatedAt: date.addingTimeInterval(-120)))
        let bytes = try JSONEncoder().encode(seed)
        try phone.merge(bytes)
        try watch.merge(bytes)
        try watch.resolveAdjustment(adjustmentID, accept: true, now: date.addingTimeInterval(-80))
        // This later timestamp is still concurrent: the phone has not received the acceptance.
        try phone.resolveAdjustment(adjustmentID, accept: false, now: date.addingTimeInterval(-60))
        return (phone, watch, id, adjustmentID, [phoneRoot, watchRoot])
    }

    @Test("Concurrent acceptance wins a later Keep in both merge orders and on replay")
    func concurrentAcceptKeep() throws {
        let state = try concurrentChoiceFixture()
        defer { for root in state.roots { try? FileManager.default.removeItem(at: root) } }
        let kept = try state.phone.encodedPlan()
        let accepted = try state.watch.encodedPlan()
        try state.phone.merge(accepted)
        try state.watch.merge(kept)
        #expect(state.phone.plan == state.watch.plan)
        #expect(state.phone.plan.entries.first(where: { $0.id == state.entryID })?.routine == .stair20)
        #expect(state.phone.plan.adjustments.first(where: { $0.id == state.adjustmentID })?.resolution == .accepted)
        let reconciled = state.phone.plan
        for store in [state.phone, state.watch] {
            try store.merge(kept)
            try store.merge(accepted)
            try store.merge(kept)
            #expect(store.plan == reconciled)
        }
    }

    @Test("A later independent manual edit survives acceptance/Keep reconciliation")
    func manualEditAfterConcurrentChoice() throws {
        let state = try concurrentChoiceFixture()
        defer { for root in state.roots { try? FileManager.default.removeItem(at: root) } }
        let oldAcceptance = try state.watch.encodedPlan()
        try state.phone.chooseRoutine(.walk5, for: state.entryID)
        let edited = try state.phone.encodedPlan()
        try state.phone.merge(oldAcceptance)
        try state.watch.merge(edited)
        #expect(state.phone.plan == state.watch.plan)
        #expect(state.phone.plan.entries.first(where: { $0.id == state.entryID })?.routine == .walk5)
        // The resolution records the historical choice; it does not undo a subsequent edit.
        #expect(state.phone.plan.adjustments.first(where: { $0.id == state.adjustmentID })?.resolution == .accepted)
        try state.phone.merge(oldAcceptance)
        #expect(state.phone.plan.entries.first(where: { $0.id == state.entryID })?.routine == .walk5)
    }

    @Test("Completion links stay monotonic when a concurrent Keep is replayed")
    func completedConcurrentChoice() throws {
        let state = try concurrentChoiceFixture()
        defer { for root in state.roots { try? FileManager.default.removeItem(at: root) } }
        let kept = try state.phone.encodedPlan()
        let actual = UUID()
        try state.watch.complete(state.entryID, recordIDs: [actual])
        let completed = try state.watch.encodedPlan()
        try state.phone.merge(completed)
        try state.watch.merge(kept)
        #expect(state.phone.plan == state.watch.plan)
        for store in [state.phone, state.watch] {
            try store.merge(kept)
            try store.merge(completed)
            let entry = try #require(store.plan.entries.first(where: { $0.id == state.entryID }))
            #expect(entry.routine == .stair20)
            #expect(entry.completedRecordIDs == [actual])
            #expect(store.plan.adjustments.first(where: { $0.id == state.adjustmentID })?.resolution == .accepted)
        }
    }

    @Test("Reused adjustment or entry identities are rejected before modifying the plan")
    func conflictingIdentities() throws {
        let state = try concurrentChoiceFixture()
        defer { for root in state.roots { try? FileManager.default.removeItem(at: root) } }
        let original = state.phone.plan
        var forged = state.watch.plan
        let adjustment = try #require(forged.adjustments.first)
        forged.adjustments[0] = .init(id: adjustment.id, entryID: UUID(), baseRevision: adjustment.baseRevision,
            originalRoutine: adjustment.originalRoutine, proposedRoutine: adjustment.proposedRoutine,
            evaluatedAt: adjustment.evaluatedAt, expiresAt: adjustment.expiresAt, resolution: .accepted,
            updatedAt: adjustment.updatedAt)
        #expect(throws: WeeklyWorkoutPlan.MergeFailure.self) { try state.phone.merge(JSONEncoder().encode(forged)) }
        #expect(state.phone.plan == original)
        forged = state.watch.plan
        var entry = try #require(forged.entries.first)
        entry.dayKey = WeeklyWorkoutPlan.dayKey(Date().addingTimeInterval(86_400), calendar: .current)
        forged.put(entry)
        #expect(throws: WeeklyWorkoutPlan.MergeFailure.self) { try state.phone.merge(JSONEncoder().encode(forged)) }
        #expect(state.phone.plan == original)
    }

}
