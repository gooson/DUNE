import Foundation
import Testing
@testable import DUNE

@Suite("CompetitionModel")
@MainActor
struct CompetitionModelTests {
    @Test("Connecting previews local scores without publishing. Only selected events receive corrections.")
    func consentAndReceipts() async {
        let client = Client()
        let model = client.model()
        await model.refreshIfParticipating()
        #expect(client.interactive.isEmpty)
        await model.connect()
        #expect(model.localScores?.activityPoints == 80)
        #expect(model.enabledEvents.isEmpty)
        #expect(client.sent.isEmpty)
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        await model.refreshIfParticipating()
        #expect(client.sent == [80])
        #expect(client.events == [.weeklyActivity])
        client.points = 40
        await model.refresh()
        #expect(client.sent == [80, 40])
        await model.updateConsent(events: [.fiveK], preview: model.localScores)
        #expect(client.sent == [80, 40, 1_300])
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) == nil)
        #expect(client.store.state?.receipts.count == 1)
    }

    @Test("A confirmed receipt survives a silent resume for the same account only")
    func silentResume() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        let restored = client.model()
        await restored.refreshIfParticipating()
        #expect(restored.connection == .connected)
        #expect(client.interactive == [true, false])
        #expect(client.sent == [80])
        client.account = "another"
        let changed = client.model()
        await changed.refreshIfParticipating()
        #expect(changed.connection == .disconnected)
        #expect(client.store.state == nil)
        #expect(client.sent == [80])
    }

    @Test("An iPad rank link never resolves against the same row ID after an account switch")
    func rankRouteAccountSwitch() async throws {
        let client = Client()
        let model = client.model(phone: false)
        await model.connect()
        let first = try #require(model.ranking(event: .weeklyActivity, scope: .world, previous: false))
        let entry = try #require(first.localEntry)
        let route = CompetitionRankRoute(
            generation: model.generation, entryID: entry.id, event: .weeklyActivity,
            scope: .world, previous: false, week: first.week
        )
        #expect(route.resolve(in: model) == entry)
        client.account = "other"
        client.onPlayerChange?()
        #expect(route.resolve(in: model) == nil)
        client.published[.weeklyActivity] = 240
        await model.connect()
        let second = try #require(model.ranking(event: .weeklyActivity, scope: .world, previous: false))
        #expect(second.localEntry?.id == entry.id)
        #expect(second.localEntry?.score == 240)
        #expect(route.resolve(in: model) == nil)
    }

    @Test("A changed account during board lookup clears all state before submission")
    func identityChanged() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.beforeReturn = { client.account = "another" }
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.connection == .disconnected)
        #expect(model.nickname == nil)
        #expect(model.localScores == nil)
        #expect(client.store.state == nil)
        #expect(client.sent.isEmpty)
    }

    @Test("Opt-out invalidates in-flight work and removes ranking and Watch caches")
    func optOut() async {
        let client = Client()
        let model = client.model()
        var summary: CompetitionRank?
        model.onSummaryChange = { entry, _ in summary = entry }
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(summary?.rank == 4)
        client.points = 90
        client.beforeReturn = { await model.updateConsent(events: []) }
        await model.refresh()
        #expect(client.sent == [80])
        #expect(client.store.state == nil)
        #expect(summary == nil)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) == nil)
    }

    @Test("No evidence and out-of-bounds scores are never sent", arguments: [nil, 0, -5, 701] as [Int?])
    func noEvidence(points: Int?) async {
        let client = Client()
        client.points = points
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(client.sent.isEmpty)
        if points == nil { #expect(model.status == .noEvidence) }
    }

    @Test("Wrong occurrence or crossing the week boundary suppresses the old score")
    func occurrence() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.returnOld = true
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.status == .unavailable)
        client.returnOld = false
        client.beforeReturn = { client.date.addTimeInterval(604_800) }
        await model.refresh()
        #expect(client.sent.isEmpty)
        client.points = 30
        await model.refresh()
        #expect(client.sent == [30])
    }

    @Test("A failed submission stores no receipt, then retries with new evidence")
    func retry() async {
        let client = Client()
        client.failSubmission = true
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(client.store.state?.receipts.isEmpty == true)
        #expect(model.status == .offline)
        client.failSubmission = false
        client.points = 60
        await model.refresh()
        #expect(client.sent == [60])
        #expect(model.status == .loaded)
    }

    @Test("A failed evidence read cannot resubmit a previous local preview")
    func unavailableEvidence() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        #expect(model.localScores?.activityPoints == 80)
        client.failEvidence = true
        await model.updateConsent(events: [.weeklyActivity, .fiveK], preview: model.localScores)
        #expect(model.localScores == nil)
        #expect(model.status == .unavailable)
        #expect(client.sent.isEmpty)
    }

    @Test("An in-flight submission cannot recreate consent after opt-out")
    func lateReceipt() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.afterSubmission = { await model.updateConsent(events: []) }
        await model.updateConsent(events: [.weeklyActivity, .fiveK], preview: model.localScores)
        #expect(client.sent == [80])
        #expect(client.store.state == nil)
        #expect(model.enabledEvents.isEmpty)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) == nil)
    }

    @Test("iPad can read both scopes and previous results without submitting")
    func readOnly() async {
        let client = Client()
        let model = client.model(phone: false)
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.enabledEvents.isEmpty)
        #expect(model.localScores == nil)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false)?.localEntry?.rank == 4)
        #expect(model.ranking(event: .weeklyActivity, scope: .friends, previous: false)?.localEntry?.rank == 2)
        let previous = await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        #expect(previous?.week.end == CompetitionWeek.containing(client.date).start)
        #expect(client.sent.isEmpty)
    }

    @Test("Production gate denies consent and publication but allows preview and rankings")
    func publicationGate() async {
        let client = Client()
        let model = client.model(publishing: false)
        await model.connect()
        #expect(model.canSubmit && !model.publicationAvailable)
        #expect(model.localScores?.activityPoints == 80)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) != nil)
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(!model.hasSavedConsent)
        #expect(client.store.state == nil)
        #expect(client.sent.isEmpty)
    }

    @Test("An automatic sign-in failure revokes persisted consent before reconnecting")
    func silentFailure() async throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: [.weeklyActivity]))
        let model = client.model()
        client.failAuthentication = true
        await model.refreshIfParticipating()
        #expect(!model.hasSavedConsent)
        #expect(client.store.state == nil)
        client.failAuthentication = false
        await model.connect()
        #expect(model.enabledEvents.isEmpty)
        #expect(client.sent.isEmpty)
    }

    @Test("Disconnect without authenticating removes saved consent")
    func offlineWithdrawal() throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: [.weeklyActivity]))
        let model = client.model()
        #expect(model.hasSavedConsent)
        model.disconnect()
        #expect(!model.hasSavedConsent)
        #expect(client.store.state == nil)
        #expect(client.interactive.isEmpty)
    }

    @Test("A score on a second phone is never adopted, even when the preview matches", arguments: [40, 80])
    func existingRemote(score: Int) async {
        let client = Client()
        client.published[.weeklyActivity] = score
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.status == .publishingConflict)
        #expect(client.store.state?.receipts.isEmpty == true)
        #expect(client.sent.isEmpty)
    }

    @Test("A changed remote score blocks automatic correction on this installation")
    func remoteCorrectionConflict() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        client.published[.weeklyActivity] = 100
        client.points = 65
        await model.refreshIfParticipating()
        #expect(client.requested.last == [.weeklyActivity])
        #expect(model.status == .publishingConflict)
        #expect(client.sent == [80])
        #expect(client.store.state?.receipts[CompetitionEvent.weeklyActivity.leaderboardID]?.score == 80)
    }

    @Test("A changed score and a new week both require a fresh acknowledgment")
    func stalePreview() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.points = 65
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.status == .previewChanged)
        #expect(model.localScores?.activityPoints == 65)
        client.date.addTimeInterval(604_800)
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(model.status == .previewChanged)
        #expect(!model.hasSavedConsent)
        #expect(client.sent.isEmpty)
    }

    @Test("A successful correction refreshes both scopes and Watch after a concurrent read of the old score")
    func rankingDuringSubmission() async {
        let client = Client()
        let model = client.model()
        var watchScore: Int?
        model.onSummaryChange = { entry, _ in watchScore = entry?.score }
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        client.points = 60
        client.beforeSubmission = {
            for scope in [CompetitionScope.world, .friends] {
                let old = await model.loadRanking(event: .weeklyActivity, scope: scope, previous: false)
                #expect(old?.localEntry?.score == 80)
            }
        }
        await model.refresh()
        #expect(client.sent == [80, 60])
        for scope in [CompetitionScope.world, .friends] {
            let current = model.ranking(event: .weeklyActivity, scope: scope, previous: false)
            #expect(current?.localEntry?.score == 60)
        }
        #expect(watchScore == 60)
    }

    @Test("An old response cannot replace a newer result and previous cache expires on Monday")
    func rankingOrder() async {
        let client = Client()
        let model = client.model(phone: false)
        await model.connect()
        client.beforeRanking = {
            client.published[.weeklyActivity] = 120
            await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        }
        await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: true)?.localEntry?.score == 120)
        client.date.addTimeInterval(604_800)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: true) == nil)
        client.failRanking = true
        await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        #expect(model.status == .offline)
        client.failRanking = false
        await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        #expect(model.status == .loaded)
    }

    @Test("An old consent file restored after revocation cannot grant access")
    func staleConsentFile() throws {
        let id = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: id))
        let folder = FileManager.default.temporaryDirectory.appending(path: id)
        defer {
            defaults.removePersistentDomain(forName: id)
            try? FileManager.default.removeItem(at: folder)
        }
        let store = CompetitionParticipationStore(directory: folder, defaults: defaults)
        try store.save(.init(account: "A", events: [.weeklyActivity, .fiveK]))
        let file = try #require(FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first)
        let stale = try Data(contentsOf: file)
        #expect(CompetitionParticipationStore(directory: folder, defaults: defaults).state?.events.count == 2)
        try store.save(.init(account: "A", events: [.weeklyActivity]))
        try stale.write(to: file)
        #expect(CompetitionParticipationStore(directory: folder, defaults: defaults).state == nil)
        try store.save(nil)
        try stale.write(to: file)
        #expect(CompetitionParticipationStore(directory: folder, defaults: defaults).state == nil)
    }

    @MainActor
    private final class Client: CompetitionClient, CompetitionEvidenceFetching {
        var account = "first"
        var player: CompetitionPlayer? { CompetitionPlayer(account: account, nickname: "DUNE") }
        var onPlayerChange: (() -> Void)?
        var beforeReturn: (() async -> Void)?
        var date = Date(timeIntervalSinceReferenceDate: 100_000)
        var points: Int? = 80
        var returnOld = false
        var failEvidence = false
        var failAuthentication = false
        var failRanking = false
        var published: [CompetitionEvent: Int] = [:]
        var requested: [Set<CompetitionEvent>] = []
        var beforeRanking: (() async -> Void)?
        var beforeSubmission: (() async -> Void)?
        var afterSubmission: (() async -> Void)?
        var failSubmission = false
        var sent: [Int] = []
        var events: [CompetitionEvent] = []
        var interactive: [Bool] = []
        let store = CompetitionParticipationStore()

        func model(phone: Bool = true, publishing: Bool = true) -> CompetitionModel {
            CompetitionModel(
                client: self, evidence: self, store: store, canSubmit: phone,
                publicationAvailable: publishing, now: { self.date }
            )
        }

        func fetchScores(
            week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>
        ) async throws -> CompetitionScores {
            requested.append(events)
            return try await fetchScores(week: week, now: now)
        }

        func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores {
            if failEvidence { throw CompetitionError.unavailable }
            return CompetitionScores(week: week, days: [], activityPoints: points, fiveKSeconds: 1_300, updatedAt: now)
        }

        func authenticate(interactive: Bool) async throws {
            self.interactive.append(interactive)
            if failAuthentication { throw CompetitionError.unavailable }
        }
        func disconnect() {}
        func show(event: CompetitionEvent, challenge: Bool) throws {}

        func board(
            event: CompetitionEvent, previous: Bool, validate: () throws -> Void
        ) async throws -> any CompetitionBoard {
            let week = CompetitionWeek.containing(date.addingTimeInterval(previous || returnOld ? -604_800 : 0))
            let action = beforeReturn
            beforeReturn = nil
            await action?()
            try validate()
            return Board(client: self, week: week, event: event)
        }
    }

    private struct Board: CompetitionBoard {
        let client: Client
        let week: CompetitionWeek
        let event: CompetitionEvent

        func publishedScore() async throws -> Int? { client.published[event] }

        func submit(_ score: Int) async throws {
            if client.failSubmission { throw URLError(.notConnectedToInternet) }
            let before = client.beforeSubmission
            client.beforeSubmission = nil
            await before?()
            client.published[event] = score
            client.sent.append(score)
            client.events.append(event)
            let action = client.afterSubmission
            client.afterSubmission = nil
            await action?()
        }

        func ranking(scope: CompetitionScope, validate: () throws -> Void) async throws -> CompetitionRanking {
            if client.failRanking { throw URLError(.notConnectedToInternet) }
            let score = client.published[event] ?? 80
            let action = client.beforeRanking
            client.beforeRanking = nil
            await action?()
            let row = CompetitionRank(
                id: "local", nickname: "DUNE", score: score, rank: scope == .world ? 4 : 2, isLocalPlayer: true
            )
            return CompetitionRanking(entries: [row], localEntry: row, totalCount: 5, updatedAt: client.date, week: week)
        }
    }
}
