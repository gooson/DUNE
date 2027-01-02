import Foundation
import SwiftData
import Testing
@testable import DUNE

@MainActor
struct LifeCloudSyncTests {
    @Test func followsExistingCloudPreferenceByDefault() throws {
        let suite = "LifePreference-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(LifeCloudSync.isEnabled(in: defaults))
        defaults.set(false, forKey: CloudSyncPreferenceStore.storageKey)
        #expect(!LifeCloudSync.isEnabled(in: defaults))
        defaults.set(true, forKey: CloudSyncPreferenceStore.storageKey)
        #expect(LifeCloudSync.isEnabled(in: defaults))
    }

    private func store() throws -> LifeCloudStore {
        let schema = Schema([HabitDefinition.self, HabitLog.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(
            schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return LifeCloudStore(container: container, meals: try MealStore(inMemory: true),
                              defaults: try #require(UserDefaults(suiteName: "LifeTest-" + UUID().uuidString)))
    }

    @Test func recognizedMealReferenceRoundTripsAcrossLifeDocuments() throws {
        let left = try store()
        let right = try store()
        let ledger = IntakeLedger()
        let photo = MealPhotoCandidate(name: "Lunch bowl", evidence: "visual clue", estimatedAmount: 150)
        let food = MealItem(name: "Rice", quantity: nil, unit: .grams, basisAmount: 100,
                            basisNutrients: MealNutrients(energyKcal: 130), source: "Fixture", sourceID: "rice")
        var linked = MealItem.fromPhoto(photo).linkingNutrition(from: food)
        linked.isEstimated = false
        var meal = MealRecord(consumedAt: Date.now.addingTimeInterval(-60), kind: .lunch, items: [linked])
        try left.meals.save(meal)
        let first = try left.capture(ledger: ledger)
        let bytes = try PropertyListEncoder().encode(first)
        let received = try PropertyListDecoder().decode(LifeCloudDocument.self, from: bytes)
        try right.apply(received, previous: LifeCloudDocument(), ledger: ledger) { _ in }
        #expect(try right.meals.cloudRecords().first?.items == [linked])
        meal.items[0].name = "Edited bowl"
        try right.meals.save(meal)
        let edited = try right.capture(ledger: ledger)
        try left.apply(edited, previous: first, ledger: ledger) { _ in }
        #expect(try left.meals.cloudRecords().first?.items == meal.items)
        try left.meals.delete(meal.id)
        try right.apply(left.capture(ledger: ledger), previous: edited, ledger: ledger) { _ in }
        #expect(try right.meals.cloudRecords().isEmpty)
    }

    @Test func independentDevicesMergeEditAndDelete() throws {
        let phone = try store()
        let mac = try store()
        let date = Date.now.addingTimeInterval(-60)
        var first = IntakeLedger()
        var second = IntakeLedger()
        let water = IntakeRecord(kind: .water, amount: 300, consumedAt: date, source: .phone)
        let coffee = IntakeRecord(kind: .caffeine, amount: 85, consumedAt: date, source: .tablet)
        first.insert(water)
        second.insert(coffee)
        let habit = HabitDefinition(name: "Read", iconCategory: .health, habitType: .check,
                                    goalValue: 1, goalUnit: nil, frequency: .daily)
        let log = HabitLog(date: date, value: 1)
        phone.context.insert(habit)
        phone.context.insert(log)
        log.habitDefinition = habit
        try phone.context.save()
        phone.defaults.set(habit.id.uuidString, forKey: LifeJournalPins.key)
        let food = MealItem(name: "Rice", quantity: 100, unit: .grams, basisAmount: 100,
                            basisNutrients: MealNutrients(energyKcal: 130), source: "Fixture")
        let meal = MealRecord(consumedAt: date, kind: .snack, items: [food])
        try phone.meals.save(meal, exportRequested: true)
        let left = try phone.capture(ledger: first)
        let right = try mac.capture(ledger: second)
        let merged = try left.reconcile(local: right, base: [:]).upload
        let bytes = try PropertyListEncoder().encode(merged)
        let remote = try PropertyListDecoder().decode(LifeCloudDocument.self, from: bytes)
        try mac.apply(remote, previous: right, ledger: second) { second = $0 }
        try phone.apply(remote, previous: left, ledger: first) { first = $0 }
        #expect(try mac.capture(ledger: second) == merged)
        #expect(try phone.capture(ledger: first) == merged)
        #expect(try mac.meals.pendingExports().isEmpty)
        #expect(try phone.meals.pendingExports().count == 1)
        #expect(second.records.count == 2)
        #expect(try mac.context.fetch(FetchDescriptor<HabitLog>()).first?.habitDefinition?.id == habit.id)
        #expect(mac.defaults.string(forKey: LifeJournalPins.key) == habit.id.uuidString)

        let macHabit = try #require(mac.context.fetch(FetchDescriptor<HabitDefinition>()).first)
        macHabit.name = "Book"
        try mac.context.save()
        try mac.meals.delete(meal.id)
        second.remove(id: water.id)
        let updated = try merged.reconcile(local: mac.capture(ledger: second), base: merged.fingerprints).upload
        try phone.apply(updated, previous: merged, ledger: first) { first = $0 }
        #expect(habit.name == "Book")
        #expect(first.records[water.id] == nil)
        #expect(first.deleted.contains(water.id))
        #expect(try phone.meals.cloudRecords().isEmpty)
        #expect(try phone.meals.exportJob(for: meal.id)?.target == nil)
        #expect(try updated.reconcile(local: merged, base: merged.fingerprints).upload == updated)
        #expect(try updated.reconcile(local: phone.capture(ledger: first), base: updated.fingerprints).upload == updated)
    }

    @Test func emptyInstallAndConflictingEdits() throws {
        let base = LifeCloudDocument(rows: ["a": Data([1])])
        let changed = LifeCloudDocument(rows: ["a": Data([2])])
        #expect(try base.reconcile(local: .init(), base: [:]).upload == base)
        #expect(try base.reconcile(local: changed, base: base.fingerprints).upload == changed)
        let other = LifeCloudDocument(rows: ["a": Data([3]), "b": Data([4])])
        let conflict = try changed.reconcile(local: other, base: base.fingerprints)
        #expect(conflict.conflicts == ["a"])
        #expect(conflict.upload.rows == ["a": Data([2]), "b": Data([4])])
        #expect(conflict.download == other)
        let deletion = try base.reconcile(local: .init(), base: base.fingerprints).upload
        let edit = try deletion.reconcile(local: changed, base: base.fingerprints)
        #expect(edit.download == changed)
        #expect(edit.upload == deletion)
        #expect(try deletion.reconcile(local: changed, base: deletion.fingerprints).upload == changed)
    }

    @Test func deletingParentWhileOfflineNeverOrphansNewLogs() throws {
        let id = UUID()
        let parent = "habit/" + id.uuidString
        let log = "log/" + UUID().uuidString
        let pin = "pin/" + id.uuidString
        let base = LifeCloudDocument(rows: [parent: Data([1])])
        let deleted = LifeCloudDocument(rows: [parent: Data()])
        let edited = LifeCloudDocument(rows: [parent: Data([1]), pin: Data("true".utf8),
            log: try LifeCloudDocument.encode(["parent": id])])
        let fromPhone = try deleted.reconcile(local: edited, base: base.fingerprints)
        #expect(fromPhone.upload == deleted)
        #expect(fromPhone.download == edited)
        let fromMac = try edited.reconcile(local: .init(), base: base.fingerprints)
        #expect(fromMac.upload == edited)
        #expect(fromMac.download.rows.isEmpty)
        #expect(fromMac.conflicts == [parent, pin, log])
    }

    @Test func importedMealsAndAutomaticLogsStayLocal() throws {
        let device = try store()
        let food = MealItem(name: "Rice", quantity: 100, unit: .grams, basisAmount: 100,
                            basisNutrients: MealNutrients(energyKcal: 130), source: "Fixture")
        var imported = MealRecord(consumedAt: .now, kind: .snack, items: [food], importedHealthID: UUID())
        try device.meals.save(imported)
        imported.importedHealthID = nil
        #expect(throws: MealStoreError.self) {
            try device.meals.applyCloudRecords([imported.id: imported])
        }
        let habit = HabitDefinition(name: "Exercise", iconCategory: .health, habitType: .check,
                                    goalValue: 1, goalUnit: nil, frequency: .daily)
        let log = HabitLog(date: .now, value: 1, isAutoCompleted: true)
        device.context.insert(habit)
        device.context.insert(log)
        log.habitDefinition = habit
        try device.context.save()
        let doc = try device.capture(ledger: .init())
        #expect(doc.rows.count == 1)
        try device.apply(doc, previous: doc, ledger: .init()) { _ in Issue.record("Unexpected intake write") }
        #expect(try device.meals.records(on: .now).count == 1)
        #expect(try device.context.fetch(FetchDescriptor<HabitLog>()).count == 1)
    }

    @Test func accountMismatchAndInvalidPayloadFailClosed() throws {
        let state = LifeCloudSync.Checkpoint(owner: Data([1]))
        #expect(throws: LifeCloudDocument.Failure.self) { try state.check(Data([2])) }
        let store = try store()
        let broken = LifeCloudDocument(rows: ["meal/" + UUID().uuidString: Data([1])])
        #expect(throws: (any Error).self) {
            try store.apply(broken, previous: .init(), ledger: .init()) { _ in Issue.record("Unexpected save") }
        }
        #expect(!store.context.hasChanges)
        #expect(try store.meals.cloudRecords().isEmpty)
    }

    private actor Cloud: LifeCloudExchanging {
        var owner = Data([1])
        var contents = LifeCloudDocument()
        var saves = 0
        var offline = false

        func account() -> Data { owner }
        func setOffline(_ value: Bool) { offline = value }
        func switchAccount() { owner = Data([2]) }

        func read(knownTag: String?) -> (LifeCloudDocument, String?)? {
            let tag = saves > 0 ? String(saves) : nil
            if tag != nil && knownTag == tag { return nil }
            return (contents, tag)
        }

        func save(_ document: LifeCloudDocument, owner: Data) throws -> String? {
            if offline { throw URLError(.notConnectedToInternet) }
            guard owner == self.owner else { throw LifeCloudDocument.Failure.accountChanged }
            contents = document
            saves += 1
            return String(saves)
        }
    }

    @Test(arguments: [true, false])
    func freshDeviceRejectsWatchReplayAfterDeletion(replayBeforeSync: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cloud = Cloud()
        let record = IntakeRecord(kind: .water, amount: 270, consumedAt: .now, source: .watch)
        let key = "intake/" + record.id.uuidString
        _ = try await cloud.save(.init(rows: [key: Data()]), owner: Data([1]))
        var ledger = IntakeLedger()
        if replayBeforeSync { ledger.insert(record) }
        let device = try store()
        let sync = LifeCloudSync(checkpointURL: folder.appending(path: "state"))
        try await sync.exchange(transport: cloud, local: device,
                                readIntake: { ledger }, saveIntake: { ledger = $0 })
        #expect(ledger.deleted.contains(record.id))
        ledger.insert(record)
        #expect(ledger.records.isEmpty)
        var reads = 0
        try await sync.exchange(transport: cloud, local: device, readIntake: {
            reads += 1
            return ledger
        }, saveIntake: { _ in Issue.record("Unexpected save") })
        #expect(reads == 1)
        #expect(await cloud.saves == 1)
    }

    @Test func partialFailureDoesNotTurnNextMealEditIntoConflict() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cloud = Cloud()
        let food = MealItem(name: "Rice", quantity: 100, unit: .grams, basisAmount: 100,
                            basisNutrients: MealNutrients(energyKcal: 130), source: "Fixture")
        var meal = MealRecord(consumedAt: .now, kind: .snack, items: [food])
        let water = IntakeRecord(kind: .water, amount: 220, consumedAt: .now, source: .phone)
        let key = "meal/" + meal.id.uuidString
        var doc = LifeCloudDocument(rows: [key: try LifeCloudDocument.encode(meal),
            "intake/" + water.id.uuidString: try LifeCloudDocument.encode(water)])
        _ = try await cloud.save(doc, owner: Data([1]))
        let device = try store()
        let sync = LifeCloudSync(checkpointURL: folder.appending(path: "state"))
        var ledger = IntakeLedger()
        do {
            try await sync.exchange(transport: cloud, local: device, readIntake: { ledger },
                                    saveIntake: { _ in throw CocoaError(.fileWriteOutOfSpace) })
            Issue.record("Expected disk failure")
        } catch CocoaError.fileWriteOutOfSpace {}
        #expect(try device.meals.cloudRecords() == [meal])
        meal.kind = .lunch
        doc.rows[key] = try LifeCloudDocument.encode(meal)
        _ = try await cloud.save(doc, owner: Data([1]))
        try await sync.exchange(transport: cloud, local: device,
                                readIntake: { ledger }, saveIntake: { ledger = $0 })
        #expect(try device.meals.cloudRecords() == [meal])
        #expect(ledger.records[water.id] == water)
        #expect(await cloud.saves == 2)
    }

    @Test func checkpointsSurviveOfflineRetryRelaunchAndAccountChange() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cloud = Cloud()
        let phone = try store()
        let mac = try store()
        var primary = IntakeLedger()
        var secondary = IntakeLedger()
        let record = IntakeRecord(kind: .water, amount: 230, consumedAt: .now, source: .phone)
        primary.insert(record)
        func syncPhone() async throws {
            try await LifeCloudSync(checkpointURL: folder.appending(path: "phone/state")).exchange(
                transport: cloud, local: phone, readIntake: { primary }, saveIntake: { primary = $0 })
        }
        func syncMac() async throws {
            try await LifeCloudSync(checkpointURL: folder.appending(path: "mac/state")).exchange(
                transport: cloud, local: mac, readIntake: { secondary }, saveIntake: { secondary = $0 })
        }
        try await syncPhone()
        try await syncMac()
        try await syncMac()
        #expect(secondary.records[record.id] == record)
        #expect(await cloud.saves == 1)
        secondary.records[record.id]?.amount = 370
        await cloud.setOffline(true)
        do { try await syncMac(); Issue.record("Offline upload succeeded") }
        catch let error as URLError { #expect(error.code == .notConnectedToInternet) }
        await cloud.setOffline(false)
        try await syncMac()
        try await syncPhone()
        #expect(primary.records[record.id]?.amount == 370)
        primary.remove(id: record.id)
        try await syncPhone()
        try await syncMac()
        #expect(secondary.records.isEmpty)
        #expect(await cloud.saves == 3)
        await cloud.switchAccount()
        secondary.insert(IntakeRecord(kind: .water, amount: 100, consumedAt: .now, source: .tablet))
        do { try await syncMac(); Issue.record("Uploaded to a different account") }
        catch LifeCloudDocument.Failure.accountChanged { }
        #expect(await cloud.saves == 3)
    }
}
