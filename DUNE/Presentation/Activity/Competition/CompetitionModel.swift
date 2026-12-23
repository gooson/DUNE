import Foundation
import Observation

enum CompetitionConnection { case disconnected, connecting, connected, unavailable }
enum CompetitionStatus {
    case idle, refreshing, loaded, noEvidence, evidenceUnavailable, unavailable, offline, publishingConflict, previewChanged
}

@MainActor
@Observable
final class CompetitionModel {
    private struct Key: Hashable {
        let event: CompetitionEvent
        let scope: CompetitionScope
        let previous: Bool
    }

    private struct RankingFailure {
        let week: CompetitionWeek
        let status: CompetitionStatus
    }

    private let client: any CompetitionClient
    private let evidence: any CompetitionEvidenceFetching
    private let store: any CompetitionParticipationStoring
    private let reminderScheduler: (any CompetitionReminderScheduling)?
    private let now: () -> Date
    private var account: String?
    private var reminderRevision = UUID()
    private(set) var generation = UUID()
    private var rankings: [Key: CompetitionRanking] = [:]
    private var rankingFailures: [Key: RankingFailure] = [:]
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false
    @ObservationIgnored private var needsAllEvents = false
    @ObservationIgnored private var requestIDs: [Key: UUID] = [:]
    @ObservationIgnored private var backgroundRetryDeferred = false
    @ObservationIgnored private var authenticatedDuringConnection = false
    @ObservationIgnored var onSummaryChange: (@MainActor (CompetitionRank?, Date?) -> Void)?

    let canSubmit: Bool
    private(set) var publicationAvailable: Bool
    private(set) var remindersEnabled: Bool
    private(set) var reminderPermissionDenied = false
    private(set) var hasSavedConsent: Bool
    private(set) var hasRememberedConnection: Bool
    private(set) var connection = CompetitionConnection.disconnected
    private(set) var nickname: String?
    private(set) var enabledEvents: Set<CompetitionEvent> = []
    private(set) var challengeEnabled = false
    private var syncedChallengeWeek: CompetitionWeek?
    private(set) var localScores: CompetitionScores?
    private(set) var isRefreshing = false
    private(set) var status = CompetitionStatus.idle

    var summaryEvent: CompetitionEvent {
        let candidates = CompetitionEvent.allCases.filter { !publicationAvailable || enabledEvents.contains($0) }
        return candidates.first(where: { ranking(event: $0, scope: .world, previous: false)?.localEntry != nil })
            ?? candidates.first ?? .weeklyActivity
    }

    func canBrowse(_ event: CompetitionEvent) -> Bool {
        connection == .connected && (!publicationAvailable || enabledEvents.contains(event) || event == .ironTotal)
    }

    init(
        client: any CompetitionClient,
        evidence: any CompetitionEvidenceFetching,
        store: any CompetitionParticipationStoring,
        canSubmit: Bool,
        publicationAvailable: Bool,
        reminderScheduler: (any CompetitionReminderScheduling)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.client = client
        self.evidence = evidence
        self.store = store
        self.canSubmit = canSubmit
        self.publicationAvailable = canSubmit && publicationAvailable
        self.reminderScheduler = reminderScheduler
        self.remindersEnabled = store.state?.remindersEnabled == true
        self.hasSavedConsent = store.state?.events.isEmpty == false
        self.hasRememberedConnection = store.rememberedAccount != nil
        self.now = now
        client.onPlayerChange = { [weak self] in self?.playerDidChange() }
    }

    func connect() async {
        await connect(interactive: true)
    }

    /// Lifecycle notifications may resume a previously opted-in phone, never present a sign-in sheet.
    func refreshIfParticipating() async {
        checkIdentity()
        guard hasSavedConsent, !backgroundRetryDeferred else { return }
        await restoreConnection()
    }

    /// Restore an existing connection on relaunch or foreground activation, including read-only devices.
    func restoreConnection() async {
        checkIdentity()
        guard !Task.isCancelled, hasSavedConsent || store.rememberedAccount != nil else { return }
        if hasSavedConsent && !publicationAvailable {
            disconnect()
            return
        }
        if connection == .connected {
            if hasSavedConsent { await refresh(allEvents: false) }
        } else {
            await connect(interactive: false)
        }
    }

    private func connect(interactive: Bool) async {
        guard !Task.isCancelled, connection != .connecting, connection != .connected else { return }
        backgroundRetryDeferred = false
        authenticatedDuringConnection = false
        connection = .connecting
        let token = generation
        do {
            do {
                try await client.authenticate(interactive: interactive)
            } catch {
                // A successful GameKit callback can arrive before a timed-out await resumes.
                guard token == generation, !Task.isCancelled,
                      authenticatedDuringConnection, client.player != nil else { throw error }
            }
            guard token == generation else { return }
            try Task.checkCancellation()
            guard let player = client.player, !player.account.isEmpty else { throw CompetitionError.unavailable }
            if let previous = store.state?.account ?? store.rememberedAccount, previous != player.account {
                // Only an explicit sign-in may start a new account's unpublished preview.
                if !interactive {
                    disconnect()
                    return
                }
                hasSavedConsent = false
                remindersEnabled = false
                rememberAccount(nil)
                try store.save(nil)
            }
            account = player.account
            nickname = player.nickname
            rememberAccount(player.account)
            enabledEvents = publicationAvailable ? store.state?.events ?? [] : []
            challengeEnabled = enabledEvents.contains(.weeklyActivity) && store.state?.challengeEnabled == true
            connection = .connected
            await refreshReminders()
            await refresh(allEvents: interactive || enabledEvents.isEmpty)
        } catch {
            guard token == generation else { return }
            // Network errors, timeouts and deferred system sign-in do not withdraw consent.
            backgroundRetryDeferred = true
            clearSession(connection: Task.isCancelled ? .disconnected : .unavailable)
        }
    }

    func cancelConnection() {
        guard connection == .connecting else { return }
        // Another HealthKit notification must not immediately restart the canceled connection.
        backgroundRetryDeferred = true
        clearSession(connection: .disconnected)
        client.disconnect()
    }

    func disconnect() {
        clearSession(connection: .disconnected)
        client.disconnect()
        rememberAccount(nil)
        hasSavedConsent = false
        remindersEnabled = false
        do { try store.save(nil) } catch { status = .unavailable }
    }

    private func rememberAccount(_ account: String?) {
        store.rememberedAccount = account
        hasRememberedConnection = account != nil
    }

    private func clearSession(connection: CompetitionConnection) {
        cancelReminders()
        invalidate()
        account = nil
        nickname = nil
        localScores = nil
        enabledEvents = []
        challengeEnabled = false
        reminderPermissionDenied = false
        rankings.removeAll()
        onSummaryChange?(nil, nil)
        self.connection = connection
    }


    /// Only this explicit action may present the system authorization prompt.
    func setRemindersEnabled(_ enabled: Bool) async {
        checkIdentity()
        guard canSubmit, var state = store.state, !state.events.isEmpty else {
            if !enabled { cancelReminders() }
            return
        }
        // Disabling a previously saved reminder remains valid even if authentication is lost.
        if enabled {
            guard connection == .connected, state.account == account, !enabledEvents.isEmpty else { return }
        }
        reminderRevision = UUID()
        if !enabled { reminderScheduler?.cancel() }
        state.remindersEnabled = enabled
        do {
            try store.save(state)
        } catch {
            // A failed write invalidates the stored participation revision.
            disconnect()
            status = .unavailable
            return
        }
        remindersEnabled = enabled
        if enabled { await refreshReminders(requestAuthorization: true) }
        else { reminderPermissionDenied = false }
    }

    func refreshReminders(requestAuthorization: Bool = false) async {
        checkIdentity()
        guard let reminderScheduler else { return }
        let revision = reminderRevision
        guard connection == .connected, let account, remindersEnabled,
              !enabledEvents.isEmpty, store.state?.account == account,
              store.state?.remindersEnabled == true else {
            reminderScheduler.cancel()
            return
        }
        let permission = requestAuthorization
            ? await reminderScheduler.requestAuthorization() : await reminderScheduler.authorization()
        guard revision == reminderRevision, self.account == account,
              connection == .connected, remindersEnabled,
              !enabledEvents.isEmpty else { return }
        reminderPermissionDenied = permission == .denied
        if permission == .authorized { await reminderScheduler.schedule() }
        else { reminderScheduler.cancel() }
    }

    private func cancelReminders() {
        reminderRevision = UUID()
        reminderScheduler?.cancel()
    }

    private func checkIdentity() {
        guard connection == .connected else { return }
        guard let player = client.player else {
            clearSession(connection: .unavailable)
            return
        }
        if account != player.account { disconnect() }
    }

    private func playerDidChange() {
        checkIdentity()
        if connection == .connecting {
            authenticatedDuringConnection = client.player != nil
            return
        }
        guard connection != .connected, client.player != nil,
              hasSavedConsent || store.rememberedAccount != nil else { return }
        // GameKit can complete authentication after the initial wait expired.
        let token = generation
        Task { [weak self] in
            guard let self, generation == token else { return }
            await restoreConnection()
        }
    }

    private func invalidate() {
        generation = UUID()
        syncedChallengeWeek = nil
        requestIDs.removeAll()
        rankingFailures.removeAll()
        needsAllEvents = false
        needsRefresh = false
        refreshTask?.cancel()
        isRefreshing = false
        status = .idle
    }

    /// Revocations take effect immediately, even when a new event needs a fresh preview.
    func updateConsent(
        events: Set<CompetitionEvent>, preview: CompetitionScores? = nil, challengeEnabled requested: Bool? = nil
    ) async {
        checkIdentity()
        guard canSubmit else { return }
        guard connection == .connected, let account else {
            // Honor withdrawals from a settings action that raced with authentication loss.
            // Without a verified player, only narrowing the existing consent is permitted.
            guard let saved = store.state else { return }
            if events.isEmpty {
                disconnect()
                return
            }
            let retained = saved.events.intersection(events)
            let keepChallenge = saved.challengeEnabled && requested != false && retained.contains(.weeklyActivity)
            if retained != saved.events || keepChallenge != saved.challengeEnabled {
                try? saveConsent(retained, account: saved.account, challenge: keepChallenge)
            }
            return
        }
        let confirmedWeek = canOpenChallenge ? syncedChallengeWeek : nil
        invalidate()
        let token = generation
        let retained = enabledEvents.intersection(events)
        let wantsChallenge = events.contains(.weeklyActivity) && (requested ?? challengeEnabled)
        let keepChallenge = wantsChallenge && challengeEnabled
        do {
            if retained != enabledEvents || keepChallenge != challengeEnabled {
                try saveConsent(retained, account: account, challenge: keepChallenge)
            }
            guard !events.isSubset(of: retained) || wantsChallenge != keepChallenge else {
                // Removing only 5K does not invalidate a completed weekly confirmation.
                if keepChallenge { syncedChallengeWeek = confirmedWeek }
                return
            }
            guard publicationAvailable else {
                status = .unavailable
                return
            }
            isRefreshing = true
            status = .refreshing
            let date = now()
            let week = CompetitionWeek.containing(date)
            let displayed = localScores
            let latest = try await evidence.fetchScores(week: week, now: date, events: Set(CompetitionEvent.allCases))
            try validate(token, week)
            isRefreshing = false
            guard latest.week == week else { throw CompetitionError.unavailable }
            localScores = latest
            let newEvents = events.subtracting(retained).union(wantsChallenge && !keepChallenge ? [.weeklyActivity] : [])
            guard let preview, preview.week == week, displayed?.week == week,
                  newEvents.allSatisfy({ preview.canPreview($0) && displayed?.canPreview($0) == true && latest.canPreview($0) }),
                  events.allSatisfy({ event in
                      preview.score(for: event) == displayed?.score(for: event)
                          && preview.score(for: event) == latest.score(for: event)
                  }) else {
                status = .previewChanged
                return
            }
            try saveConsent(events, account: account, challenge: wantsChallenge)
            await refresh(allEvents: true, verified: latest)
        } catch {
            guard generation == token else { return }
            isRefreshing = false
            localScores = nil
            status = .unavailable
        }
    }

    private func saveConsent(_ events: Set<CompetitionEvent>, account: String, challenge: Bool) throws {
        rankings = rankings.filter { events.contains($0.key.event) }
        rankingFailures = rankingFailures.filter { events.contains($0.key.event) }
        if !events.contains(.weeklyActivity) { onSummaryChange?(nil, nil) }
        var state = store.state ?? CompetitionParticipation(account: account, events: [])
        state.events = events
        state.challengeEnabled = challenge && events.contains(.weeklyActivity)
        state.remindersEnabled = !events.isEmpty && remindersEnabled
        // Keep proof of this phone’s previous best only while weekly sharing remains enabled.
        // A receipt never grants permission to read, publish or open a challenge.
        state.receipts = state.receipts.filter { key, _ in
            (events.contains(.weeklyActivity) && key == WeeklyActivityChallenge.leaderboardID)
                || events.contains { $0.leaderboardID == key }
        }
        do {
            try store.save(events.isEmpty ? nil : state)
            if connection == .connected { enabledEvents = events }
            if events.isEmpty {
                cancelReminders()
                remindersEnabled = false
            } else if connection == .connected {
                Task { await refreshReminders() }
            }
            challengeEnabled = connection == .connected && state.challengeEnabled
            hasSavedConsent = !events.isEmpty
        } catch {
            disconnect()
            status = .unavailable
            throw error
        }
    }

    func refresh() async {
        await refresh(allEvents: true)
    }

    /// Never overlap two submissions. Superseded work drains before fresh evidence is requested.
    private func refresh(allEvents: Bool, verified: CompetitionScores? = nil) async {
        checkIdentity()
        guard !Task.isCancelled, connection == .connected else { return }
        if isRefreshing, refreshTask == nil { return }
        if let active = refreshTask, isRefreshing, !active.isCancelled {
            needsAllEvents = needsAllEvents || allEvents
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
            var full = allEvents
            var initial = verified
            repeat {
                guard generation == token else { return }
                full = full || needsAllEvents
                needsAllEvents = false
                needsRefresh = false
                if !Task.isCancelled { await performRefresh(token: token, allEvents: full, verified: initial) }
                initial = nil
                full = false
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

    private func performRefresh(token: UUID, allEvents: Bool, verified: CompetitionScores?) async {
        syncedChallengeWeek = nil
        let date = now()
        let week = CompetitionWeek.containing(date)
        let expired = localScores.map { $0.week != week } ?? false
        if expired || rankings.values.contains(where: { $0.updatedAt < week.start }) {
            if localScores != nil { onSummaryChange?(nil, nil) }
            localScores = nil
            rankings.removeAll()
        }
        var failure: CompetitionStatus?
        var rankingFailure: CompetitionStatus?
        var loadedRanking = false
        let initialRequest = UUID()
        let events = CompetitionEvent.allCases.filter { !publicationAvailable || enabledEvents.contains($0) }
        for event in events {
            for scope in [CompetitionScope.world, .friends] {
                requestIDs[Key(event: event, scope: scope, previous: false)] = initialRequest
            }
        }
        if canSubmit {
            do {
                let scores: CompetitionScores
                if let verified {
                    scores = verified
                } else {
                    // The local strength preview remains private even while the user shares other events.
                    let selected = allEvents ? Set(CompetitionEvent.allCases) : enabledEvents.union([.ironTotal])
                    scores = try await evidence.fetchScores(week: week, now: date, events: selected)
                }
                try validate(token, week)
                guard scores.week == week else { throw CompetitionError.unavailable }
                localScores = scores
                if enabledEvents.contains(where: { !scores.canPreview($0) }) {
                    failure = .evidenceUnavailable
                }
            } catch {
                guard (try? validate(token, week)) != nil else { return }
                localScores = nil
                failure = .unavailable
            }
        }

        for event in events {
            var request = initialRequest
            let score = publishableScore(event: event, week: week)
            let board: any CompetitionBoard
            do {
                try validate(token, week)
                board = try await client.board(event: event, previous: false) { try validate(token, week) }
                try validate(token, week)
                guard board.week == week else { throw CompetitionError.unavailable }
            } catch {
                guard (try? validate(token, week)) != nil else { return }
                let status = client.isOffline(error) ? CompetitionStatus.offline : .unavailable
                for scope in [CompetitionScope.world, .friends] {
                    let key = Key(event: event, scope: scope, previous: false)
                    if requestIDs[key] == request {
                        rankingFailures[key] = RankingFailure(week: week, status: status)
                        rankingFailure = status
                    }
                }
                if publicationAvailable, score != nil, failure != .publishingConflict {
                    failure = status
                }
                continue
            }

            if publicationAvailable, let score {
                do {
                    let result = try await submitIfNeeded(score, event: event, board: board, token: token)
                    try validate(token, week)
                    switch result {
                    case .conflict:
                        failure = .publishingConflict
                    case .submitted:
                        // A detail view may have read the old score while submission was in flight.
                        request = UUID()
                        for scope in [CompetitionScope.world, .friends] {
                            requestIDs[Key(event: event, scope: scope, previous: false)] = request
                        }
                    case .unchanged:
                        break
                    }
                } catch {
                    guard (try? validate(token, week)) != nil else { return }
                    if failure != .publishingConflict {
                        failure = client.isOffline(error) ? .offline : .unavailable
                    }
                }
            }

            // A publication failure cannot prevent browsing the leaderboard.
            // Likewise, restricted or failed friends data cannot erase global standings.
            for scope in [CompetitionScope.world, .friends] {
                let key = Key(event: event, scope: scope, previous: false)
                guard requestIDs[key] == request else { continue }
                do {
                    if try await read(board, key: key, token: token, week: week, request: request) != nil {
                        loadedRanking = true
                    }
                    try validate(token, week)
                } catch {
                    guard (try? validate(token, week)) != nil else { return }
                    if requestIDs[key] == request {
                        let status = client.isOffline(error) ? CompetitionStatus.offline : .unavailable
                        rankingFailures[key] = RankingFailure(week: week, status: status)
                        rankingFailure = status
                    }
                }
            }
        }
        // The hidden Best Score board has independent authorization and no public standings.
        // Its errors must not discard the ordinary Most Recent Score results above.
        guard (try? validate(token, week)) != nil else { return }
        if publicationAvailable, challengeEnabled, enabledEvents.contains(.weeklyActivity),
           localScores?.canPreview(.weeklyActivity) == true,
           let points = localScores?.activityPoints, (1...700).contains(points) {
            do {
                let board = try await client.challengeBoard { try validate(token, week) }
                try validate(token, week)
                guard board.week == week else { throw CompetitionError.unavailable }
                let result = try await submitIfNeeded(
                    points, event: .weeklyActivity, board: board, token: token, challenge: true
                )
                try validate(token, week)
                if result == .conflict {
                    failure = .publishingConflict
                } else {
                    if result == .submitted {
                        let remote = try await board.publishedScore()
                        try validate(token, week)
                        guard remote == points else { throw CompetitionError.unavailable }
                    }
                    if hasChallengeReceipt(for: week, points: points) { syncedChallengeWeek = week }
                }
            } catch {
                guard (try? validate(token, week)) != nil else { return }
                failure = failure ?? (client.isOffline(error) ? .offline : .unavailable)
            }
        }
        guard (try? validate(token, week)) != nil else { return }
        let preview = events.isEmpty ? CompetitionEvent.allCases : events
        let noEvidence = canSubmit && !preview.contains { localScores?.score(for: $0) != nil }
        status = failure ?? (loadedRanking ? nil : rankingFailure) ?? (noEvidence ? .noEvidence : .loaded)
    }

    private enum SubmissionResult { case unchanged, submitted, conflict }

    private func publishableScore(event: CompetitionEvent, week: CompetitionWeek) -> Int? {
        guard let scores = localScores, scores.canPreview(event) else { return nil }
        if let score = scores.score(for: event), score > 0 { return score }
        guard event == .ironTotal, store.state?.receipts[event.leaderboardID]?.start == week.start else { return nil }
        return 0
    }

    /// Most Recent Score has no compare-and-swap. Two devices racing the first submission
    /// still require a separate release check. Never adopt an existing remote value as our own.
    private func submitIfNeeded(
        _ score: Int, event: CompetitionEvent, board: any CompetitionBoard, token: UUID, challenge: Bool = false
    ) async throws -> SubmissionResult {
        try validate(token, board.week)
        guard publicationAvailable, let state = store.state, state.account == account, state.events.contains(event),
              enabledEvents.contains(event), canSubmit, score >= 0,
              !challenge || (event == .weeklyActivity && challengeEnabled && state.challengeEnabled),
              score <= event.maximumScore else { return .unchanged }
        let leaderboardID = challenge ? WeeklyActivityChallenge.leaderboardID : event.leaderboardID
        let receipt = CompetitionParticipation.Receipt(start: board.week.start, score: score)
        let prior = state.receipts[leaderboardID]
        let expected = prior?.start == board.week.start ? prior?.score : nil
        // Known empty strength history can correct an existing score but never creates a zero-score entry.
        guard score > 0 || (event == .ironTotal && expected != nil) else { return .unchanged }
        let published = try await board.publishedScore()
        try validate(token, board.week)
        guard published == expected else { return .conflict }
        if challenge, let published, published >= score { return .unchanged }
        guard prior != receipt else { return .unchanged }
        try await board.submit(score)
        try validate(token, board.week)
        // A reminder toggle can save a newer participation record while Game Center is suspended.
        // Merge only this receipt into the latest account-bound consent.
        guard var latest = store.state, latest.account == account,
              latest.events.contains(event), enabledEvents.contains(event),
              latest.receipts[leaderboardID] == prior,
              !challenge || (challengeEnabled && latest.challengeEnabled) else { return .conflict }
        latest.receipts[leaderboardID] = receipt
        do {
            try store.save(latest)
            return .submitted
        } catch {
            disconnect()
            status = .unavailable
            throw error
        }
    }

    func ranking(event: CompetitionEvent, scope: CompetitionScope, previous: Bool) -> CompetitionRanking? {
        let key = Key(event: event, scope: scope, previous: previous)
        let current = CompetitionWeek.containing(now())
        guard connection == .connected, client.player?.account == account,
              let result = rankings[key], current == .containing(result.updatedAt),
              previous ? result.week.end <= current.start : result.week == current else { return nil }
        return result
    }

    func rankingFailure(event: CompetitionEvent, scope: CompetitionScope, previous: Bool) -> CompetitionStatus? {
        let key = Key(event: event, scope: scope, previous: previous)
        guard connection == .connected, client.player?.account == account,
              let failure = rankingFailures[key], failure.week == .containing(now()) else { return nil }
        return failure.status
    }

    @discardableResult
    func loadRanking(
        event: CompetitionEvent, scope: CompetitionScope, previous: Bool
    ) async -> CompetitionRanking? {
        checkIdentity()
        guard canBrowse(event) else { return nil }
        let token = generation
        let week = CompetitionWeek.containing(now())
        let key = Key(event: event, scope: scope, previous: previous)
        let request = UUID()
        requestIDs[key] = request
        do {
            let board = try await client.board(event: event, previous: previous) { try validate(token, week) }
            try validate(token, week)
            guard previous ? board.week.end <= week.start : board.week == week else {
                throw CompetitionError.unavailable
            }
            guard requestIDs[key] == request else { return nil }
            let result = try await read(board, key: key, token: token, week: week, request: request)
            try validate(token, week)
            guard requestIDs[key] == request else { return nil }
            return result
        } catch {
            if requestIDs[key] == request, (try? validate(token, week)) != nil {
                rankingFailures[key] = RankingFailure(week: week, status: client.isOffline(error) ? .offline : .unavailable)
            }
            return nil
        }
    }

    private func read(
        _ board: any CompetitionBoard, key: Key, token: UUID, week: CompetitionWeek, request: UUID
    ) async throws -> CompetitionRanking? {
        let result = try await board.ranking(scope: key.scope) { try validate(token, week) }
        try validate(token, week)
        guard result.week == board.week else { throw CompetitionError.unavailable }
        guard requestIDs[key] == request else { return nil }
        rankings[key] = result
        rankingFailures.removeValue(forKey: key)
        if publicationAvailable, enabledEvents.contains(.weeklyActivity), key.event == .weeklyActivity, key.scope == .world, !key.previous {
            onSummaryChange?(result.localEntry, result.localEntry == nil ? nil : result.updatedAt)
        }
        return result
    }

    private func hasChallengeReceipt(for week: CompetitionWeek, points: Int) -> Bool {
        guard let state = store.state, state.account == account, state.challengeEnabled,
              state.events.contains(.weeklyActivity),
              let receipt = state.receipts[WeeklyActivityChallenge.leaderboardID] else { return false }
        return receipt.start == week.start && (1...700).contains(points) && receipt.score >= points && receipt.score <= 700
    }

    var canOpenChallenge: Bool {
        let week = CompetitionWeek.containing(now())
        guard publicationAvailable, connection == .connected, let account, client.player?.account == account,
              challengeEnabled, enabledEvents.contains(.weeklyActivity), !isRefreshing,
              syncedChallengeWeek == week, localScores?.week == week, localScores?.canPreview(.weeklyActivity) == true,
              let points = localScores?.activityPoints else { return false }
        return hasChallengeReceipt(for: week, points: points)
    }

    @discardableResult
    func showGameCenter(event: CompetitionEvent, challenge: Bool, reportFailure: Bool = true) -> Bool {
        checkIdentity()
        guard canBrowse(event) else { return false }
        if challenge {
            guard event == .weeklyActivity, canOpenChallenge else { return false }
        }
        do {
            try client.show(event: event, challenge: challenge)
            return true
        } catch {
            if reportFailure { status = .unavailable }
            return false
        }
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
