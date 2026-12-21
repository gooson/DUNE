import Foundation
import Observation

enum CompetitionConnection { case disconnected, connecting, connected, unavailable }
enum CompetitionStatus { case idle, refreshing, loaded, noEvidence, unavailable, offline }

@MainActor
@Observable
final class CompetitionModel {
    private struct Key: Hashable {
        let event: CompetitionEvent
        let scope: CompetitionScope
        let previous: Bool
    }

    private let client: any CompetitionClient
    private let evidence: any CompetitionEvidenceFetching
    private let store: any CompetitionParticipationStoring
    private let now: () -> Date
    private var account: String?
    private var generation = UUID()
    private var rankings: [Key: CompetitionRanking] = [:]
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false
    @ObservationIgnored var onSummaryChange: (@MainActor (CompetitionRank?, Date?) -> Void)?

    let canSubmit: Bool
    private(set) var connection = CompetitionConnection.disconnected
    private(set) var nickname: String?
    private(set) var enabledEvents: Set<CompetitionEvent> = []
    private(set) var localScores: CompetitionScores?
    private(set) var isRefreshing = false
    private(set) var status = CompetitionStatus.idle

    init(
        client: any CompetitionClient,
        evidence: any CompetitionEvidenceFetching,
        store: any CompetitionParticipationStoring,
        canSubmit: Bool,
        now: @escaping () -> Date = Date.init
    ) {
        self.client = client
        self.evidence = evidence
        self.store = store
        self.canSubmit = canSubmit
        self.now = now
        client.onPlayerChange = { [weak self] in self?.checkIdentity() }
    }

    func connect() async {
        await connect(interactive: true)
    }

    /// Lifecycle notifications may resume a previously opted-in phone, never present a sign-in sheet.
    func refreshIfParticipating() async {
        checkIdentity()
        guard canSubmit, store.state?.events.isEmpty == false else { return }
        if connection == .connected {
            await refresh()
        } else {
            await connect(interactive: false)
        }
    }

    private func connect(interactive: Bool) async {
        guard !Task.isCancelled, connection != .connecting, connection != .connected else { return }
        connection = .connecting
        let token = generation
        do {
            try await client.authenticate(interactive: interactive)
            guard token == generation else { return }
            try Task.checkCancellation()
            guard let player = client.player, !player.account.isEmpty else { throw CompetitionError.unavailable }
            if let saved = store.state, saved.account != player.account {
                onSummaryChange?(nil, nil)
                try store.save(nil)
                if !interactive {
                    client.disconnect()
                    connection = .disconnected
                    return
                }
            }
            account = player.account
            nickname = player.nickname
            enabledEvents = canSubmit ? store.state?.events ?? [] : []
            connection = .connected
            await refresh()
        } catch {
            guard token == generation else { return }
            client.disconnect()
            connection = interactive && !Task.isCancelled ? .unavailable : .disconnected
            if !Task.isCancelled { onSummaryChange?(nil, nil) }
        }
    }

    func disconnect() {
        invalidate()
        client.disconnect()
        account = nil
        nickname = nil
        localScores = nil
        enabledEvents = []
        rankings.removeAll()
        onSummaryChange?(nil, nil)
        connection = .disconnected
        do { try store.save(nil) } catch { status = .unavailable }
    }

    private func checkIdentity() {
        if connection == .connected, account != client.player?.account { disconnect() }
    }

    private func invalidate() {
        generation = UUID()
        needsRefresh = false
        refreshTask?.cancel()
        isRefreshing = false
        status = .idle
    }

    func updateConsent(events: Set<CompetitionEvent>) async {
        checkIdentity()
        guard canSubmit, connection == .connected, let account else { return }
        invalidate()
        rankings = rankings.filter { events.contains($0.key.event) }
        if !events.contains(.weeklyActivity) { onSummaryChange?(nil, nil) }
        var state = store.state ?? CompetitionParticipation(account: account, events: [])
        state.events = events
        state.receipts = state.receipts.filter { key, _ in events.contains { $0.leaderboardID == key } }
        do {
            try store.save(events.isEmpty ? nil : state)
            enabledEvents = events
            if !events.isEmpty { await refresh() }
        } catch {
            disconnect()
            status = .unavailable
        }
    }

    /// Never overlap two submissions. Superseded work drains before fresh evidence is requested.
    func refresh() async {
        checkIdentity()
        guard !Task.isCancelled, connection == .connected else { return }
        if let active = refreshTask, isRefreshing, !active.isCancelled {
            // Keep a successful in-flight receipt. Coalesce requests into one fresh read.
            needsRefresh = true
            await active.value
            return
        }
        let old = refreshTask
        let token = generation
        isRefreshing = true
        status = .refreshing
        let task = Task {
            await old?.value
            repeat {
                guard generation == token else { return }
                needsRefresh = false
                if !Task.isCancelled { await performRefresh(token: token) }
            } while needsRefresh && !Task.isCancelled
            guard generation == token, !Task.isCancelled else { return }
            isRefreshing = false
            refreshTask = nil
            if status == .refreshing { status = .idle }
        }
        refreshTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        if task.isCancelled, generation == token, refreshTask == task {
            isRefreshing = false
            refreshTask = nil
            if status == .refreshing { status = .idle }
        }
    }

    private func performRefresh(token: UUID) async {
        let date = now()
        let week = CompetitionWeek.containing(date)
        let expired = localScores.map { $0.week != week } ?? false
        if expired || rankings.values.contains(where: { $0.updatedAt < week.start }) {
            if localScores != nil { onSummaryChange?(nil, nil) }
            localScores = nil
            rankings.removeAll()
        }
        var failure: CompetitionStatus?
        if canSubmit {
            do {
                let scores = try await evidence.fetchScores(week: week, now: date)
                try validate(token, week)
                guard scores.week == week else { throw CompetitionError.unavailable }
                localScores = scores
            } catch {
                guard (try? validate(token, week)) != nil else { return }
                localScores = nil
                failure = .unavailable
            }
        }

        let events = CompetitionEvent.allCases.filter { !canSubmit || enabledEvents.contains($0) }
        for event in events {
            do {
                try validate(token, week)
                let board = try await client.board(event: event, previous: false) { try validate(token, week) }
                try validate(token, week)
                guard board.week == week else { throw CompetitionError.unavailable }
                if canSubmit, let score = localScores?.score(for: event) {
                    try await submitIfNeeded(score, event: event, board: board, token: token)
                    try validate(token, week)
                }
                for scope in [CompetitionScope.world, .friends] {
                    let key = Key(event: event, scope: scope, previous: false)
                    _ = try await read(board, key: key, token: token, week: week)
                    try validate(token, week)
                }
            } catch {
                guard (try? validate(token, week)) != nil else { return }
                failure = client.isOffline(error) ? .offline : .unavailable
            }
        }
        guard (try? validate(token, week)) != nil else { return }
        let preview = events.isEmpty ? CompetitionEvent.allCases : events
        let noEvidence = canSubmit && !preview.contains { localScores?.score(for: $0) != nil }
        status = failure ?? (noEvidence ? .noEvidence : .loaded)
    }

    private func submitIfNeeded(
        _ score: Int, event: CompetitionEvent, board: any CompetitionBoard, token: UUID
    ) async throws {
        try validate(token, board.week)
        guard var state = store.state, state.account == account, state.events.contains(event),
              enabledEvents.contains(event), canSubmit, score > 0,
              score <= (event == .weeklyActivity ? 700 : 7 * 86_400) else { return }
        let receipt = CompetitionParticipation.Receipt(start: board.week.start, score: score)
        guard state.receipts[event.leaderboardID] != receipt else { return }
        try await board.submit(score)
        try validate(token, board.week)
        state.receipts[event.leaderboardID] = receipt
        do {
            try store.save(state)
        } catch {
            disconnect()
            status = .unavailable
            throw error
        }
    }

    func ranking(event: CompetitionEvent, scope: CompetitionScope, previous: Bool) -> CompetitionRanking? {
        let key = Key(event: event, scope: scope, previous: previous)
        guard let result = rankings[key], previous || result.week == .containing(now()) else { return nil }
        return result
    }

    @discardableResult
    func loadRanking(
        event: CompetitionEvent, scope: CompetitionScope, previous: Bool
    ) async -> CompetitionRanking? {
        checkIdentity()
        guard connection == .connected, !canSubmit || enabledEvents.contains(event) else { return nil }
        let token = generation
        let week = CompetitionWeek.containing(now())
        let key = Key(event: event, scope: scope, previous: previous)
        do {
            let board = try await client.board(event: event, previous: previous) { try validate(token, week) }
            try validate(token, week)
            guard previous ? board.week.end <= week.start : board.week == week else {
                throw CompetitionError.unavailable
            }
            let result = try await read(board, key: key, token: token, week: week)
            try validate(token, week)
            return result
        } catch {
            if (try? validate(token, week)) != nil { status = client.isOffline(error) ? .offline : .unavailable }
            return nil
        }
    }

    private func read(
        _ board: any CompetitionBoard, key: Key, token: UUID, week: CompetitionWeek
    ) async throws -> CompetitionRanking {
        let result = try await board.ranking(scope: key.scope) { try validate(token, week) }
        try validate(token, week)
        guard result.week == board.week else { throw CompetitionError.unavailable }
        rankings[key] = result
        if canSubmit, key.event == .weeklyActivity, key.scope == .world, !key.previous {
            onSummaryChange?(result.localEntry, result.localEntry == nil ? nil : result.updatedAt)
        }
        return result
    }

    func showGameCenter(event: CompetitionEvent, challenge: Bool) {
        checkIdentity()
        guard connection == .connected, !canSubmit || enabledEvents.contains(event) else { return }
        do { try client.show(event: event, challenge: challenge) } catch { status = .unavailable }
    }

    private func validate(_ token: UUID, _ week: CompetitionWeek) throws {
        try Task.checkCancellation()
        checkIdentity()
        guard connection == .connected, generation == token else { throw CancellationError() }
        guard week == .containing(now()) else {
            if localScores?.week == week {
                localScores = nil
                onSummaryChange?(nil, nil)
            }
            rankings = rankings.filter { $0.value.updatedAt >= week.end }
            throw CancellationError()
        }
    }
}
