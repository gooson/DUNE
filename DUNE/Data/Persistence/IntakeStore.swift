import Foundation
import Observation
#if os(iOS)
import UIKit
#endif

private struct IntakeStateFile<State: Codable> {
    let url: URL?
    let isFixture: Bool

    init(_ name: String) {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-test-intake") {
            isFixture = true
            // Only an explicit fixture UUID opts into disk persistence. Never use a raw argument as a path.
            guard arguments.contains("--ui-test-intake-recent"),
                  let flag = arguments.firstIndex(of: "--ui-test-intake-persistent-id"),
                  let value = arguments.dropFirst(flag + 1).first,
                  let id = UUID(uuidString: value) else {
                url = nil
                return
            }
            url = URL.applicationSupportDirectory
                .appending(path: "IntakeUITests", directoryHint: .isDirectory)
                .appending(path: id.uuidString, directoryHint: .isDirectory)
                .appending(path: name)
            return
        }
#endif
        isFixture = false
        url = URL.applicationSupportDirectory
            .appending(path: "Intake", directoryHint: .isDirectory)
            .appending(path: name)
    }

    func load(defaultValue: @autoclosure () -> State) throws -> State {
        guard let url else { return defaultValue() }
        do {
            return try JSONDecoder().decode(State.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            let initial = defaultValue()
            if isFixture { try save(initial) }
            return initial
        }
    }

    func save(_ state: State) throws {
        guard let url else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

#if DEBUG
private func recentIntakeFixture(now: Date) -> IntakeLedger {
    let calendar = Calendar.current
    var ledger = IntakeLedger()
    ledger.coffeeFavorites = [
        CoffeeServing(name: "Fixture black", caffeineMG: 90, volumeML: nil, includesWater: false),
        CoffeeServing(name: "Fixture decaf", caffeineMG: 15, volumeML: 150, includesWater: false)
    ].compactMap { try? CoffeeFavorite($0, at: now) }
    if let start = calendar.date(byAdding: .day, value: -100, to: now) {
        try? ledger.setGoals(IntakeGoals(water: 2_000, caffeine: 400), at: start)
    }
    for (offset, water, caffeine) in [(-40, 250, 50), (-10, 500, 80), (-3, 325, 85)] {
        guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
        let morning = calendar.startOfDay(for: day).addingTimeInterval(9 * 3_600)
        ledger.insert(IntakeRecord(kind: .water, amount: water, consumedAt: morning, source: .phone))
        let coffee = offset == -3 ? CoffeeDetails(name: "Test latte", volumeML: 275, includesWater: true) : nil
        ledger.insert(IntakeRecord(
            kind: .caffeine, amount: caffeine, consumedAt: morning.addingTimeInterval(3_600),
            source: .phone, coffee: coffee
        ))
    }
    return ledger
}
#endif

#if os(iOS)
@MainActor @Observable
final class IntakePhoneStore {
    static let shared = IntakePhoneStore()

    private let file = IntakeStateFile<IntakeLedger>("phone-v1.json")
    private var ledger = IntakeLedger()
    private var loadingFailed = false
    private var undo: (token: UUID, revision: Int, before: IntakeLedger)?
    var undoToken: UUID? { undo?.revision == ledger.revision ? undo?.token : nil }
    var isReadUnavailable: Bool { loadingFailed }
    var badgeEvidenceLedger: IntakeLedger? { loadingFailed ? nil : ledger }
    var allowsConnectivity: Bool { !file.isFixture }

    private init() {
        do { ledger = try file.load(defaultValue: initialLedger()) }
        catch { loadingFailed = true }
    }

    private func initialLedger() -> IntakeLedger {
#if DEBUG
        guard file.isFixture else { return ledger }
        let arguments = ProcessInfo.processInfo.arguments
        var result = arguments.contains("--ui-test-intake-recent") ? recentIntakeFixture(now: .now) : ledger
        if arguments.contains("--ui-test-coffee-comparison") {
            let time = Date()
            let local: IntakeSource = UIDevice.current.userInterfaceIdiom == .pad ? .tablet : .phone
            for source in [local, .watch] {
                let coffee = CoffeeDetails(name: nil, volumeML: source == .watch ? 250 : 300,
                                           includesWater: source != .watch)
                result.insert(IntakeRecord(kind: .caffeine, amount: 80, consumedAt: time,
                                           source: source, coffee: coffee))
            }
        }
        return result
#else
        return ledger
#endif
    }

    func retryRead() {
        guard loadingFailed else { return }
        do {
            ledger = try file.load(defaultValue: initialLedger())
            loadingFailed = false
            WatchSessionManager.shared.publishIntakeSnapshot()
        } catch {
            return
        }
    }

    func records(on day: Date) -> [IntakeRecord] { ledger.records(on: day) }
    func recentRecord(kind: IntakeKind) -> IntakeRecord? { ledger.recentRecord(kind: kind) }
    func dailyHistory(endingOn date: Date, days: Int) -> [IntakeDailyHistory] {
        ledger.dailyHistory(endingOn: date, days: days)
    }
    func goals(on day: Date) -> IntakeGoals { ledger.goals(on: day) }
    func candidatePairs(on day: Date) -> [IntakeCandidatePair] { ledger.candidatePairs(on: day) }

    /// The committed phone ledger is the sole water source for goal notifications.
    func confirmedWaterGoal(on day: Date) -> (value: Int, goal: Int)? {
        guard !loadingFailed else { return nil }
        return ledger.confirmedWaterGoal(on: day, now: Date())
    }

    var favorites: [CoffeeServing] { ledger.coffeeFavorites?.map(\.serving) ?? [] }

    func saveFavorite(_ serving: CoffeeServing) throws {
        var next = ledger
        next.coffeeFavorites = try CoffeeFavorite(serving, at: .now).merging(into: ledger.coffeeFavorites ?? [])
        try commit(next)
        WatchSessionManager.shared.publishIntakeSnapshot()
    }

    @discardableResult
    func save(
        id: UUID? = nil, kind: IntakeKind, amount: Int, consumedAt: Date, coffee: CoffeeDetails? = nil
    ) throws -> IntakeRecord {
        var next = ledger
        let source: IntakeSource = UIDevice.current.userInterfaceIdiom == .pad ? .tablet : .phone
        var record = IntakeRecord(kind: kind, amount: amount, consumedAt: consumedAt, source: source)
        if let id {
            guard var existing = next.records[id] else { throw IntakeError.missingRecord }
            existing.kind = kind
            existing.amount = amount
            existing.consumedAt = consumedAt
            record = existing
        }
        record.coffee = coffee
        try record.validate(now: .now)
        if id == nil { next.insert(record) }
        else { next.update(record) }
        try commitUserChange(next)
        return ledger.records[record.id] ?? record
    }

    func delete(id: UUID) throws {
        guard ledger.records[id] != nil else { throw IntakeError.missingRecord }
        var next = ledger
        next.remove(id: id)
        try commitUserChange(next)
    }

    func undoLastChange(token: UUID) throws {
        guard let undo, undoToken == token else { throw IntakeError.missingRecord }
        var restored = undo.before
        restored.processedCommands.formUnion(ledger.processedCommands)
        try commit(restored)
        self.undo = nil
        WatchSessionManager.shared.publishIntakeSnapshot()
    }

    func setGoals(_ goals: IntakeGoals) throws {
        var next = ledger
        try next.setGoals(goals, at: .now)
        try commitUserChange(next)
    }

    func resolve(_ pair: IntakeCandidatePair, include: Set<UUID>) throws {
        var next = ledger
        try next.resolve(pair, include: include)
        try commitUserChange(next)
    }

    func snapshot() -> IntakeSnapshot? {
        guard !loadingFailed, allowsConnectivity else { return nil }
        return IntakeSnapshot(ledger: ledger, now: .now)
    }

    func receive(_ command: IntakeCommand) throws {
        guard allowsConnectivity else { throw IntakeError.storageUnavailable }
        var next = ledger
        try next.receive(command, now: .now)
        try commit(next)
    }

    func applyCloudLedger(_ next: IntakeLedger) throws {
        guard allowsConnectivity else { throw IntakeError.storageUnavailable }
        try commit(next)
        undo = nil
        WatchSessionManager.shared.publishIntakeSnapshot()
    }

    private func commitUserChange(_ next: IntakeLedger) throws {
        let previous = ledger
        try commit(next)
        if previous.revision != ledger.revision {
            undo = (UUID(), ledger.revision, previous)
            WatchSessionManager.shared.publishIntakeSnapshot()
        }
    }

    private func commit(_ next: IntakeLedger) throws {
        guard !loadingFailed else { throw IntakeError.storageUnavailable }
        guard next != ledger else { return }
        let now = Date()
        let previousGoal = confirmedWaterGoal(on: now)
        var next = next
        next.revision = ledger.revision + 1
        try file.save(next)
        ledger = next
        NotificationCenter.default.post(name: LifeCloudSync.recordsChanged, object: nil)
        NotificationCenter.default.post(name: .badgeUniverseEvidenceDidChange, object: nil)
        if let goal = confirmedWaterGoal(on: now), goal.value >= goal.goal,
           previousGoal?.value != goal.value || previousGoal?.goal != goal.goal {
            Task { await DailyGoalNotificationCoordinator.shared.evaluateAfterIntakeCommit(now: now) }
        }
    }
}
#endif

#if os(watchOS)
private struct WatchIntakeOperation: Codable, Equatable {
    let command: IntakeCommand
    var failed = false
}

private struct WatchIntakeState: Codable, Equatable {
    var snapshot: IntakeSnapshot?
    var pending: [WatchIntakeOperation] = []
}

@MainActor @Observable
final class WatchIntakeStore {
    static let shared = WatchIntakeStore()

    private let file = IntakeStateFile<WatchIntakeState>("watch-v1.json")
    private var state = WatchIntakeState()
    private var loadingFailed = false
    var pendingCount: Int { state.pending.count }
    var failedCount: Int { state.pending.count(where: \.failed) }
    var allowsConnectivity: Bool { !file.isFixture }

    private init() {
        do { state = try file.load(defaultValue: initialState()) }
        catch { loadingFailed = true }
    }

    private func initialState() -> WatchIntakeState {
#if DEBUG
        if file.isFixture, ProcessInfo.processInfo.arguments.contains("--ui-test-intake-recent") {
            let now = Date()
            return WatchIntakeState(snapshot: IntakeSnapshot(ledger: recentIntakeFixture(now: now), now: now))
        }
#endif
        return state
    }

    func hasSnapshot(on day: Date) -> Bool { state.snapshot?.covers(day) == true }

    func recentRecord(kind: IntakeKind) -> IntakeRecord? {
        // A context update may arrive before the create receipt or while an undo is queued.
        let pendingIDs = Set(state.pending.compactMap { $0.command.record?.id })
        return state.snapshot?.recentRecord(kind: kind, excluding: pendingIDs)
    }

    func goals(on day: Date) -> IntakeGoals {
        guard let snapshot = state.snapshot, snapshot.covers(day),
              let end = Calendar.current.dateInterval(of: .day, for: day)?.end else {
            return IntakeGoals()
        }
        return snapshot.goals.last(where: { $0.date < end })?.goals ?? IntakeGoals()
    }

    func summary(on day: Date) -> IntakeSummary {
        let records = projectedRecords().values.filter { Calendar.current.isDate($0.consumedAt, inSameDayAs: day) }
        return IntakeSummary(records: records)
    }

    var favorites: [CoffeeServing] {
        var favorites = state.snapshot?.coffeeFavorites ?? []
        for operation in state.pending {
            if let favorite = operation.command.favorite {
                favorites = favorite.merging(into: favorites)
            }
        }
        return favorites.map(\.serving)
    }

    func saveFavorite(_ serving: CoffeeServing) throws {
        let favorite = try CoffeeFavorite(serving, at: .now)
        try enqueue(IntakeCommand(action: .saveFavorite, favorite: favorite))
    }

    @discardableResult
    func save(
        kind: IntakeKind, amount: Int, consumedAt: Date, coffee: CoffeeDetails? = nil
    ) throws -> IntakeRecord {
        let record = IntakeRecord(kind: kind, amount: amount, consumedAt: consumedAt, source: .watch, coffee: coffee)
        try record.validate(now: .now)
        try enqueue(IntakeCommand(action: .create, record: record))
        return record
    }

    func undo(id: UUID) throws {
        guard let record = projectedRecords()[id], record.source == .watch else { throw IntakeError.missingRecord }
        try enqueue(IntakeCommand(action: .delete, record: record))
    }

    func status(for id: UUID) -> IntakeDelivery {
        if let operation = state.pending.last(where: { $0.command.record?.id == id }) {
            return operation.failed ? .failed : .waiting
        }
        if state.snapshot?.records.first(where: { $0.id == id })?.inclusion == .pending { return .review }
        return .delivered
    }

    func retry() {
        refresh(skipFailed: false)
    }

    func refresh() {
        refresh(skipFailed: true)
    }

    func commandsToSend(includeFailed: Bool) -> [IntakeCommand] {
        guard !loadingFailed, allowsConnectivity else { return [] }
        return state.pending.filter { includeFailed || !$0.failed }.map(\.command)
    }

    func markFailed(_ id: UUID) {
        setFailure(true, for: id)
    }

    func markEnqueued(_ id: UUID) {
        setFailure(false, for: id)
    }

    func receive(_ snapshot: IntakeSnapshot) {
        guard allowsConnectivity else { return }
        var next = state
        apply(snapshot, to: &next)
        if next != state { persistCallback(next) }
    }

    func receive(_ receipt: IntakeReceipt) {
        guard allowsConnectivity else { return }
        guard let snapshot = receipt.snapshot else {
            markFailed(receipt.commandID)
            return
        }
        var next = state
        apply(snapshot, to: &next)
        next.pending.removeAll { $0.command.id == receipt.commandID }
        if next != state { persistCallback(next) }
    }

    private func refresh(skipFailed: Bool) {
        loadIfNecessary()
        guard allowsConnectivity else { return }
        WatchConnectivityManager.shared.flushIntakeCommands(includeFailed: !skipFailed)
        WatchConnectivityManager.shared.requestIntakeSnapshot()
    }

    private func enqueue(_ command: IntakeCommand) throws {
        loadIfNecessary()
        var next = state
        next.pending.append(WatchIntakeOperation(command: command))
        try commit(next)
        guard allowsConnectivity else { return }
        WatchConnectivityManager.shared.flushIntakeCommands()
    }

    private func projectedRecords() -> [UUID: IntakeRecord] {
        var records: [UUID: IntakeRecord] = [:]
        for record in state.snapshot?.records ?? [] { records[record.id] = record }
        for operation in state.pending {
            guard let record = operation.command.record else { continue }
            switch operation.command.action {
            case .create:
                if records[record.id] == nil { records[record.id] = record }
            case .delete:
                records.removeValue(forKey: record.id)
            case .saveFavorite:
                continue
            }
        }
        return records
    }

    private func apply(_ snapshot: IntakeSnapshot, to state: inout WatchIntakeState) {
        guard snapshot.shouldReplace(state.snapshot) else { return }
        state.snapshot = snapshot
    }

    private func setFailure(_ failed: Bool, for id: UUID) {
        guard allowsConnectivity else { return }
        var next = state
        guard let index = next.pending.firstIndex(where: { $0.command.id == id }),
              next.pending[index].failed != failed else { return }
        next.pending[index].failed = failed
        persistCallback(next)
    }

    private func loadIfNecessary() {
        guard loadingFailed else { return }
        do {
            state = try file.load(defaultValue: initialState())
            loadingFailed = false
        } catch { return }
    }

    private func persistCallback(_ next: WatchIntakeState) {
        do { try commit(next) }
        catch { return }
    }

    private func commit(_ next: WatchIntakeState) throws {
        guard !loadingFailed else { throw IntakeError.storageUnavailable }
        try file.save(next)
        state = next
    }
}
#endif
