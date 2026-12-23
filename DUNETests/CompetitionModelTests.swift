import Foundation
import GameKit
import Testing
import UIKit
@testable import DUNE

@Suite("CompetitionModel")
@MainActor
struct CompetitionModelTests {
    @Test("Iron Total has independent consent, large whole-kg scores, corrections and known-empty withdrawal")
    func ironTotalConsentAndCorrection() async throws {
        let client = Client()
        client.strength = CompetitionStrengthScore(contributions: [], kilograms: 800_000)
        try client.store.save(.init(account: client.account, events: [.weeklyActivity]))
        let model = client.model()
        await model.restoreConnection()
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(client.published[.ironTotal] == nil)
        await model.refresh()
        await model.updateConsent(events: [.weeklyActivity, .ironTotal], preview: model.localScores)
        #expect(client.published[.ironTotal] == 800_000)
        #expect(model.enabledEvents.contains(.ironTotal))
        client.strength = CompetitionStrengthScore(contributions: [], kilograms: 5600)
        await model.refresh()
        #expect(client.published[.ironTotal] == 5600)
        client.strength = nil
        await model.refresh()
        #expect(client.published[.ironTotal] == 5600)
        client.strength = CompetitionStrengthScore(contributions: [], kilograms: nil)
        await model.refresh()
        #expect(client.published[.ironTotal] == 0)
        await model.updateConsent(events: [.weeklyActivity])
        #expect(!model.enabledEvents.contains(.ironTotal))
        #expect(client.store.state?.receipts[CompetitionEvent.ironTotal.leaderboardID] == nil)
    }

    @Test("Iron Total only allows a new consent after a successfully read preview, even when no sets exist")
    func ironTotalUnavailablePreview() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        let unavailable = model.localScores
        await model.updateConsent(events: [.ironTotal], preview: unavailable)
        #expect(model.enabledEvents.isEmpty)
        #expect(client.published[.ironTotal] == nil)
        #expect(model.status == .previewChanged)
        client.strength = .init(contributions: [], kilograms: nil)
        await model.refresh()
        await model.updateConsent(events: [.ironTotal], preview: model.localScores)
        #expect(model.enabledEvents == [.ironTotal])
        #expect(client.published[.ironTotal] == nil)
    }

    @Test("Partial evidence failure never submits an unobserved event and is visible despite a healthy ranking")
    func partialStrengthEvidence() async throws {
        let client = Client()
        client.strength = .init(contributions: [], kilograms: 5600)
        try client.store.save(.init(account: client.account, events: [.weeklyActivity, .ironTotal], challengeEnabled: true))
        client.previewedEvents = [.ironTotal]
        let model = client.model()
        await model.restoreConnection()
        #expect(client.published[.ironTotal] == 5600)
        #expect(client.published[.weeklyActivity] == nil)
        #expect(client.challengeSent.isEmpty)
        #expect(model.status == .evidenceUnavailable)
        client.previewedEvents = [.weeklyActivity, .ironTotal]
        client.strength = .init(contributions: [], kilograms: nil)
        client.failBoardEvent = .ironTotal
        await model.refresh()
        #expect(client.published[.ironTotal] == 5600)
        #expect(model.status == .offline)
        client.failBoardEvent = nil
        await model.refresh()
        #expect(client.published[.ironTotal] == 0)
    }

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

    @Test("An existing participant's previously missing 15 km run is backfilled on relaunch")
    func historicalFiveKBackfill() async throws {
        let client = Client()
        let week = CompetitionPreseason.week
        client.date = week.start.addingTimeInterval(86_400)
        try client.store.save(.init(account: client.account, events: [.fiveK]))
        client.store.rememberedAccount = client.account
        let start = week.start.addingTimeInterval(3_600)
        let samples = (0..<75).map { index in
            CardioWorkoutDetail.DistanceSample(
                interval: DateInterval(start: start.addingTimeInterval(Double(index) * 49), duration: 48),
                meters: 200
            )
        }
        let end = try #require(samples.last).interval.end
        let workout = DateInterval(start: start, end: end)
        client.recordedWorkouts = [.init(
            id: UUID(), interval: workout, activeSeconds: workout.duration,
            runningDistances: samples
        )]

        let model = client.model()
        await model.refreshIfParticipating()
        #expect(model.localScores?.fiveKSeconds == 1_224)
        #expect(client.published[.fiveK] == 1_224)
        #expect(client.store.state?.receipts[CompetitionEvent.fiveK.leaderboardID]?.score == 1_224)
        await model.refreshIfParticipating()
        #expect(client.sent == [1_224])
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
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) != nil)
        #expect(model.ranking(event: .weeklyActivity, scope: .friends, previous: false) != nil)
        client.failSubmission = false
        client.points = 60
        await model.refresh()
        #expect(client.sent == [60])
        #expect(model.status == .loaded)
    }

    @Test("A failed first-publication lookup leaves successfully loaded rankings available")
    func rankingsDespitePublicationFailure() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.failPublishedScore = true
        await model.updateConsent(events: [.fiveK], preview: model.localScores)
        #expect(model.status == .unavailable)
        #expect(client.sent.isEmpty)
        #expect(model.ranking(event: .fiveK, scope: .world, previous: false) != nil)
        #expect(model.ranking(event: .fiveK, scope: .friends, previous: false) != nil)
        await model.loadRanking(event: .fiveK, scope: .world, previous: false)
        #expect(model.status == .unavailable)
        #expect(model.rankingFailure(event: .fiveK, scope: .world, previous: false) == nil)
    }

    @Test("A failed world or friend scope does not prevent loading the other scope", arguments: [CompetitionScope.world, .friends])
    func independentRankingScopes(failed: CompetitionScope) async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.failRankingScope = failed
        await model.updateConsent(events: [.fiveK], preview: model.localScores)
        let other: CompetitionScope = failed == .world ? .friends : .world
        #expect(client.published[.fiveK] == 1_300)
        #expect(model.ranking(event: .fiveK, scope: failed, previous: false) == nil)
        #expect(model.ranking(event: .fiveK, scope: other, previous: false)?.localEntry?.score == 1_300)
        #expect(model.status == .loaded)
        #expect(model.rankingFailure(event: .fiveK, scope: failed, previous: false) == .offline)
        #expect(model.rankingFailure(event: .fiveK, scope: other, previous: false) == nil)
        client.failRankingScope = nil
        await model.refresh()
        #expect(model.ranking(event: .fiveK, scope: failed, previous: false)?.localEntry?.score == 1_300)
        #expect(model.rankingFailure(event: .fiveK, scope: failed, previous: false) == nil)
        #expect(client.sent == [1_300])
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

    @Test("The preseason and the first regular week share the same KST boundary")
    func preseasonBoundary() throws {
        let week = CompetitionPreseason.week
        let start = try Date("2026-12-22T03:01:00+09:00", strategy: .iso8601)
        let end = try Date("2026-12-28T00:00:00+09:00", strategy: .iso8601)
        #expect(week.start == start)
        #expect(week.end == end)
        let duration = week.end.timeIntervalSince(week.start)
        #expect(CompetitionWeek.containing(week.start) == week)
        #expect(CompetitionWeek.containing(week.end.addingTimeInterval(-0.01)) == week)
        let regular = CompetitionWeek.containing(week.end)
        #expect(regular.start == week.end)
        let following = try Date("2027-01-04T00:00:00+09:00", strategy: .iso8601)
        #expect(regular.end == following)
        #expect(week.matchesOccurrence(start: week.start, duration: duration))
        #expect(week.matchesOccurrence(start: week.start.addingTimeInterval(0.25), duration: duration))
        #expect(!week.matchesOccurrence(start: week.end, duration: duration))
        #expect(!week.matchesOccurrence(start: week.start, duration: 604_801))
        #expect(!week.matchesOccurrence(start: week.start, duration: .nan))
        #expect(regular.matchesOccurrence(start: week.end, duration: CompetitionWeek.duration))
        #expect(!regular.matchesOccurrence(start: week.end.addingTimeInterval(60), duration: CompetitionWeek.duration))
        #expect(CompetitionPreseason.leaderboardID(for: .weeklyActivity) == "dune.test.activity.weekly.v1")
    }

    @Test("The real GameKit preseason occurrence contains the entire configured DUNE round")
    func retainedPreseasonOccurrence() throws {
        let week = CompetitionPreseason.week
        let serverStart = try Date("2026-12-21T14:00:00Z", strategy: .iso8601)
        let serverEnd = try Date("2026-12-28T00:00:00Z", strategy: .iso8601)
        let duration = serverEnd.timeIntervalSince(serverStart)
        #expect(duration == 554_400)
        #expect(week.matchesOccurrence(start: serverStart, duration: duration))
        #expect(!week.matchesOccurrence(start: serverStart, duration: week.start.timeIntervalSince(serverStart) + 60))
        #expect(!week.matchesOccurrence(start: week.start.addingTimeInterval(60), duration: duration))
        #expect(!CompetitionWeek.containing(week.end).matchesOccurrence(start: serverStart, duration: duration))
    }

    @Test("A participating runner rolls into the first regular week without carrying yesterday's score")
    func regularWeekAfterPreseason() async throws {
        let client = Client()
        let preseason = CompetitionPreseason.week
        let regular = CompetitionWeek.containing(preseason.end)
        func run(start: Date, sampleSeconds: TimeInterval) -> CompetitionScoreCalculator.Workout {
            let samples = (0..<25).map { index in
                CardioWorkoutDetail.DistanceSample(
                    interval: DateInterval(start: start.addingTimeInterval(Double(index) * sampleSeconds), duration: sampleSeconds),
                    meters: 200
                )
            }
            return .init(id: UUID(), interval: DateInterval(start: start, duration: 25 * sampleSeconds),
                         activeSeconds: 25 * sampleSeconds, runningDistances: samples)
        }
        client.recordedWorkouts = [run(start: preseason.start.addingTimeInterval(3_600), sampleSeconds: 48),
                                   run(start: regular.start.addingTimeInterval(3_600), sampleSeconds: 52)]
        client.date = preseason.start.addingTimeInterval(86_400)
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity, .fiveK], preview: model.localScores)
        #expect(client.published[.fiveK] == 1_200)
        #expect(client.store.state?.receipts[CompetitionEvent.fiveK.leaderboardID]?.start == preseason.start)

        // The regular leaderboard is a new occurrence, with its own remote score.
        client.date = regular.start.addingTimeInterval(86_400)
        client.published.removeAll()
        await model.refreshIfParticipating()
        #expect(model.localScores?.week == regular)
        #expect(model.localScores?.fiveKSeconds == 1_300)
        #expect(client.published[.fiveK] == 1_300)
        #expect(client.store.state?.receipts[CompetitionEvent.fiveK.leaderboardID]?.start == regular.start)
        #expect(client.store.state?.receipts[CompetitionEvent.weeklyActivity.leaderboardID]?.start == regular.start)
        #expect(client.store.state?.events == [.weeklyActivity, .fiveK])
        #expect(client.sent.count == 4)
        await model.refreshIfParticipating()
        #expect(client.sent.count == 4)

        client.date = regular.end.addingTimeInterval(60)
        client.published.removeAll()
        await model.refreshIfParticipating()
        #expect(model.localScores?.fiveKSeconds == nil)
        #expect(client.sent.count == 4)
    }

    @Test("A failed automatic sign-in preserves consent and receipts for the same account")
    func silentFailure() async throws {
        let client = Client()
        let receipt = CompetitionParticipation.Receipt(start: CompetitionWeek.containing(client.date).start, score: 80)
        try client.store.save(.init(account: client.account, events: [.weeklyActivity],
                                   receipts: [CompetitionEvent.weeklyActivity.leaderboardID: receipt],
                                   challengeEnabled: true, remindersEnabled: true))
        client.published[.weeklyActivity] = 80
        let model = client.model()
        client.failAuthentication = true
        await model.refreshIfParticipating()
        #expect(model.connection == .unavailable)
        #expect(model.hasSavedConsent)
        #expect(model.enabledEvents.isEmpty)
        #expect(client.store.state?.receipts[CompetitionEvent.weeklyActivity.leaderboardID] == receipt)
        #expect(client.store.state?.remindersEnabled == true)
        #expect(client.sent.isEmpty)
        await model.refreshIfParticipating()
        #expect(client.interactive == [false])
        client.failAuthentication = false
        await model.connect()
        #expect(model.connection == .connected)
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(model.challengeEnabled)
        #expect(model.remindersEnabled)
        #expect(client.sent.isEmpty)
    }

    @Test("Authentication loss invalidates cached ranks and suspends publishing until the same account resumes")
    func interruptedSession() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(client.sent == [80])

        client.authenticated = false
        client.onPlayerChange?()
        #expect(model.connection == .unavailable)
        #expect(model.nickname == nil)
        #expect(model.localScores == nil)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false) == nil)
        #expect(model.hasSavedConsent)
        client.points = 40
        await model.refresh()
        #expect(client.sent == [80])

        client.authenticated = true
        await model.restoreConnection()
        #expect(model.connection == .connected)
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(client.sent == [80, 40])
    }

    @Test("A callback arriving before an authentication failure resumes restores the verified account")
    func lateSuccessDuringConnection() async throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: [.weeklyActivity]))
        let model = client.model()
        client.authenticated = false
        client.failAuthentication = true
        client.beforeAuthentication = {
            client.authenticated = true
            client.onPlayerChange?()
        }
        await model.restoreConnection()
        #expect(model.connection == .connected)
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(client.sent == [80])
    }

    @Test("Partial withdrawals and reminder opt-out survive authentication loss")
    func withdrawalWhileUnauthenticated() async throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: Set(CompetitionEvent.allCases),
                                   challengeEnabled: true, remindersEnabled: true))
        let model = client.model()
        await model.restoreConnection()
        let challengeLoads = client.challengeLoads
        client.authenticated = false
        await model.updateConsent(events: [.weeklyActivity], challengeEnabled: false)
        await model.setRemindersEnabled(false)
        #expect(model.connection == .unavailable)
        #expect(model.enabledEvents.isEmpty)
        #expect(client.store.state?.events == [.weeklyActivity])
        #expect(client.store.state?.challengeEnabled == false)
        #expect(client.store.state?.remindersEnabled == false)
        await model.updateConsent(events: Set(CompetitionEvent.allCases), challengeEnabled: true)
        #expect(client.store.state?.events == [.weeklyActivity])
        #expect(client.store.state?.challengeEnabled == false)
        client.authenticated = true
        client.points = 40
        await model.restoreConnection()
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(!model.challengeEnabled && !model.remindersEnabled)
        #expect(client.challengeLoads == challengeLoads)
    }

    @Test("Canceling sign-in keeps the saved league, while disconnecting withdraws it")
    func cancelReconnect() async throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: [.weeklyActivity]))
        let model = client.model()
        client.beforeAuthentication = { model.cancelConnection() }
        await model.connect()
        #expect(model.connection == .disconnected)
        #expect(model.hasSavedConsent)
        #expect(client.store.state?.events == [.weeklyActivity])
        #expect(client.sent.isEmpty)
        await model.refreshIfParticipating()
        #expect(client.interactive == [true])
        await model.connect()
        #expect(model.connection == .connected)
        model.disconnect()
        #expect(client.store.state == nil)
        #expect(client.store.rememberedAccount == nil)
        await model.restoreConnection()
        #expect(model.connection == .disconnected)
    }

    @Test("A read-only connection resumes after relaunch without granting score consent")
    func restoreReadOnlyConnection() async {
        let client = Client()
        let model = client.model(phone: false)
        await model.connect()
        #expect(client.store.state == nil)
        #expect(client.store.rememberedAccount == client.account)
        let restored = client.model(phone: false)
        await restored.restoreConnection()
        #expect(restored.connection == .connected)
        #expect(restored.ranking(event: .weeklyActivity, scope: .world, previous: false) != nil)
        #expect(client.interactive == [true, false])
        #expect(client.sent.isEmpty)
        client.authenticated = false
        client.onPlayerChange?()
        #expect(restored.connection == .unavailable)
        #expect(restored.hasRememberedConnection)
        restored.disconnect()
        #expect(!restored.hasRememberedConnection)
        #expect(client.store.rememberedAccount == nil)
    }

    @Test("An explicit different-account sign-in starts a fresh unpublished preview")
    func reconnectDifferentAccount() async throws {
        let client = Client()
        try client.store.save(.init(account: client.account, events: [.weeklyActivity], remindersEnabled: true))
        let model = client.model()
        client.account = "second"
        await model.connect()
        #expect(model.connection == .connected)
        #expect(!model.hasSavedConsent)
        #expect(!model.remindersEnabled)
        #expect(model.enabledEvents.isEmpty)
        #expect(client.store.state == nil)
        #expect(client.store.rememberedAccount == "second")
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
        #expect(client.requested.last == [.weeklyActivity, .ironTotal])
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
        #expect(model.rankingFailure(event: .weeklyActivity, scope: .world, previous: true) == .offline)
        #expect(model.status == .loaded)
        client.failRanking = false
        await model.loadRanking(event: .weeklyActivity, scope: .world, previous: true)
        #expect(model.rankingFailure(event: .weeklyActivity, scope: .world, previous: true) == nil)
        #expect(model.status == .loaded)
    }

    @Test("Legacy weekly participation does not authorize the separate duel leaderboard")
    func legacyChallengeConsent() async throws {
        let client = Client()
        let data = Data(#"{"account":"first","events":["weeklyActivity"],"receipts":{}}"#.utf8)
        let legacy = try JSONDecoder().decode(CompetitionParticipation.self, from: data)
        #expect(!legacy.challengeEnabled)
        try client.store.save(legacy)
        let model = client.model()
        await model.refreshIfParticipating()
        #expect(model.enabledEvents == [.weeklyActivity])
        #expect(!model.challengeEnabled)
        #expect(client.sent == [80])
        #expect(client.challengeLoads == 0)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 0)
    }

    @Test("Challenge consent separately confirms the weekly preview and is revoked with weekly sharing")
    func challengePreviewAndWithdrawal() async {
        let client = Client()
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        let preview = model.localScores
        client.points = 95
        await model.updateConsent(events: [.weeklyActivity], preview: preview, challengeEnabled: true)
        #expect(model.status == .previewChanged)
        #expect(!model.challengeEnabled)
        #expect(client.challengeLoads == 0)
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(model.challengeEnabled)
        #expect(client.challengeSent == [95])
        await model.updateConsent(events: [.weeklyActivity, .fiveK], preview: model.localScores)
        #expect(model.challengeEnabled)
        await model.updateConsent(events: [.fiveK])
        #expect(!model.challengeEnabled)
        #expect(client.store.state?.challengeEnabled == false)
        #expect(client.store.state?.receipts[WeeklyActivityChallenge.leaderboardID] == nil)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 0)
    }

    @Test("Ordinary weekly corrections never lower a confirmed challenge best")
    func challengeBestScore() async {
        let client = Client()
        client.points = 500
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(client.store.state?.challengeEnabled == true)
        #expect(client.store.state?.receipts.count == 2)
        client.points = 450
        await model.refreshIfParticipating()
        #expect(client.sent == [500, 450])
        #expect(client.challengeSent == [500])
        #expect(client.store.state?.receipts[WeeklyActivityChallenge.leaderboardID]?.score == 500)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false)?.localEntry?.score == 450)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 1)
        client.points = 520
        await model.refresh()
        #expect(client.challengeSent == [500, 520])
        await model.updateConsent(events: [.weeklyActivity], challengeEnabled: false)
        client.points = 550
        await model.refreshIfParticipating()
        #expect(client.sent.last == 550)
        #expect(client.challengeSent == [500, 520])
        #expect(client.store.state?.receipts[WeeklyActivityChallenge.leaderboardID]?.score == 520)
        #expect(!model.challengeEnabled)
        #expect(!model.canOpenChallenge)
    }

    @Test("Resuming a challenge in the same week verifies the retained best without publishing a lower score")
    func challengeReenable() async {
        let client = Client()
        client.points = 500
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(model.canOpenChallenge)
        await model.updateConsent(events: [.weeklyActivity], challengeEnabled: false)
        client.points = 450
        await model.refreshIfParticipating()
        #expect(client.challengeLoads == 1)
        #expect(client.store.state?.challengeEnabled == false)
        #expect(!model.canOpenChallenge)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 0)

        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(client.challengeLoads == 2)
        #expect(client.challengeSent == [500])
        #expect(model.canOpenChallenge)
        #expect(model.status == .loaded)
        model.disconnect()
        #expect(client.store.state == nil)
        #expect(!model.canOpenChallenge)
    }

    @Test("A delayed challenge readback blocks invitations until Game Center confirms the receipt")
    func challengeReadbackRecovery() async {
        let client = Client()
        client.delayChallengeReadback = true
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(client.challengeSent == [80])
        #expect(!model.canOpenChallenge)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 0)
        #expect(model.status == .unavailable)

        client.delayChallengeReadback = false
        client.beforeChallenge = {
            #expect(!model.canOpenChallenge)
        }
        await model.refresh()
        #expect(client.challengeSent == [80])
        #expect(model.canOpenChallenge)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 1)
        client.date = client.date.addingTimeInterval(604_800)
        #expect(!model.canOpenChallenge)
    }

    @Test("Challenge errors and foreign values preserve ordinary standings and block invites")
    func challengeUnavailable() async {
        let client = Client()
        client.failChallenge = true
        let model = client.model()
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(model.status == .unavailable)
        #expect(model.ranking(event: .weeklyActivity, scope: .world, previous: false)?.localEntry?.score == 80)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        client.failChallenge = false
        client.challengePublished = 80
        client.points = 110
        await model.refresh()
        #expect(model.status == .publishingConflict)
        #expect(client.challengeSent.isEmpty)
        #expect(client.sent == [80, 110])
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(client.openedChallenges == 0)
    }

    @Test("The release gate and absent scores prevent challenge publication and invitations")
    func challengeRequiresScoreAndGate() async {
        let client = Client()
        let gated = client.model(publishing: false)
        await gated.connect()
        await gated.updateConsent(events: [.weeklyActivity], preview: gated.localScores, challengeEnabled: true)
        #expect(!gated.challengeEnabled)
        #expect(!gated.canOpenChallenge)
        gated.showGameCenter(event: .weeklyActivity, challenge: true)
        let model = client.model()
        client.points = nil
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(!model.canOpenChallenge)
        model.showGameCenter(event: .weeklyActivity, challenge: true)
        #expect(model.status == .noEvidence)
        #expect(client.openedChallenges == 0)
        #expect(client.challengeLoads == 0)
        #expect(client.challengeSent.isEmpty)
    }

    @Test("Identity changes and withdrawals supersede a pending challenge board lookup", arguments: [true, false])
    func challengeInvalidated(changeAccount: Bool) async {
        let client = Client()
        let model = client.model()
        await model.connect()
        client.beforeChallenge = {
            if changeAccount {
                client.account = "other"
            } else {
                await model.updateConsent(events: [.weeklyActivity], challengeEnabled: false)
            }
        }
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores, challengeEnabled: true)
        #expect(!model.challengeEnabled)
        #expect(client.challengeSent.isEmpty)
        #expect(model.connection == (changeAccount ? .disconnected : .connected))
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

    @Test("The remembered connection persists independently of the participation file")
    func rememberedConnectionPersistence() throws {
        let id = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: id))
        let folder = FileManager.default.temporaryDirectory.appending(path: id)
        defer { defaults.removePersistentDomain(forName: id) }
        let store = CompetitionParticipationStore(directory: folder, defaults: defaults)
        store.rememberedAccount = "A"
        let restored = CompetitionParticipationStore(directory: folder, defaults: defaults)
        #expect(restored.rememberedAccount == "A")
        #expect(restored.state == nil)
        restored.rememberedAccount = nil
        #expect(CompetitionParticipationStore(directory: folder, defaults: defaults).rememberedAccount == nil)
    }

    @Test("Reminder permission is requested only after explicit participating opt-in")
    func reminderOptIn() async {
        let client = Client()
        let scheduler = ReminderScheduler()
        let model = client.model(reminderScheduler: scheduler)
        await model.connect()
        #expect(scheduler.requests == 0)
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        #expect(scheduler.requests == 0)
        await model.setRemindersEnabled(true)
        #expect(model.remindersEnabled)
        #expect(client.store.state?.remindersEnabled == true)
        #expect(scheduler.requests == 1)
        #expect(scheduler.schedules == 1)
        await model.setRemindersEnabled(false)
        #expect(!model.remindersEnabled)
        #expect(client.store.state?.remindersEnabled == false)
        #expect(scheduler.cancellations > 0)
    }

    @Test("An in-flight receipt preserves the latest reminder choice", arguments: [false, true])
    func reminderToggleDuringSubmission(enabledAfterSubmission: Bool) async {
        let client = Client()
        let scheduler = ReminderScheduler()
        let model = client.model(reminderScheduler: scheduler)
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        await model.setRemindersEnabled(!enabledAfterSubmission)
        client.points = 60
        client.afterSubmission = {
            await model.setRemindersEnabled(enabledAfterSubmission)
        }
        await model.refresh()
        #expect(client.store.state?.remindersEnabled == enabledAfterSubmission)
        #expect(model.remindersEnabled == enabledAfterSubmission)
        #expect(client.store.state?.receipts[CompetitionEvent.weeklyActivity.leaderboardID]?.score == 60)
    }

    @Test("Five K only participation can opt in and withdrawal cancels reminders")
    func fiveKReminders() async {
        let client = Client()
        let scheduler = ReminderScheduler()
        let model = client.model(reminderScheduler: scheduler)
        await model.connect()
        await model.updateConsent(events: [.fiveK], preview: model.localScores)
        await model.setRemindersEnabled(true)
        #expect(model.remindersEnabled)
        #expect(scheduler.schedules == 1)
        await model.updateConsent(events: [])
        #expect(!model.remindersEnabled)
        #expect(scheduler.cancellations > 0)
    }

    @Test("Denied permission is visible and an account change revokes reminders")
    func reminderDenialAndAccountChange() async {
        let client = Client()
        let scheduler = ReminderScheduler()
        scheduler.permission = .denied
        let model = client.model(reminderScheduler: scheduler)
        await model.connect()
        await model.updateConsent(events: [.weeklyActivity], preview: model.localScores)
        await model.setRemindersEnabled(true)
        #expect(model.reminderPermissionDenied)
        #expect(scheduler.schedules == 0)
        client.account = "other"
        client.onPlayerChange?()
        #expect(model.connection == .disconnected)
        #expect(!model.remindersEnabled)
        #expect(client.store.state == nil)
    }

    @MainActor
    private final class ReminderScheduler: CompetitionReminderScheduling {
        var permission: CompetitionReminderAuthorization = .authorized
        var requests = 0
        var schedules = 0
        var cancellations = 0
        func authorization() async -> CompetitionReminderAuthorization { permission }
        func requestAuthorization() async -> CompetitionReminderAuthorization {
            requests += 1
            return permission
        }
        func schedule() async { schedules += 1 }
        func cancel() { cancellations += 1 }
    }

    @MainActor
    private final class Client: CompetitionClient, CompetitionEvidenceFetching {
        var account = "first"
        var authenticated = true
        var player: CompetitionPlayer? { authenticated ? CompetitionPlayer(account: account, nickname: "DUNE") : nil }
        var onPlayerChange: (() -> Void)?
        var beforeReturn: (() async -> Void)?
        var date = Date(timeIntervalSinceReferenceDate: 100_000)
        var points: Int? = 80
        var strength: CompetitionStrengthScore?
        var previewedEvents: Set<CompetitionEvent>?
        var recordedWorkouts: [CompetitionScoreCalculator.Workout]?
        var returnOld = false
        var failEvidence = false
        var failAuthentication = false
        var beforeAuthentication: (() -> Void)?
        var failRanking = false
        var failBoardEvent: CompetitionEvent?
        var failRankingScope: CompetitionScope?
        var failPublishedScore = false
        var published: [CompetitionEvent: Int] = [:]
        var requested: [Set<CompetitionEvent>] = []
        var beforeRanking: (() async -> Void)?
        var beforeSubmission: (() async -> Void)?
        var afterSubmission: (() async -> Void)?
        var failSubmission = false
        var challengeLoads = 0
        var challengePublished: Int?
        var delayChallengeReadback = false
        var challengeSent: [Int] = []
        var openedChallenges = 0
        var failChallenge = false
        var beforeChallenge: (() async -> Void)?
        var sent: [Int] = []
        var events: [CompetitionEvent] = []
        var interactive: [Bool] = []
        let store = CompetitionParticipationStore()

        func model(phone: Bool = true, publishing: Bool = true,
                   reminderScheduler: (any CompetitionReminderScheduling)? = nil) -> CompetitionModel {
            CompetitionModel(
                client: self, evidence: self, store: store, canSubmit: phone,
                publicationAvailable: publishing,
                reminderScheduler: reminderScheduler, now: { self.date }
            )
        }

        func fetchScores(
            week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>
        ) async throws -> CompetitionScores {
            requested.append(events)
            if let recordedWorkouts {
                return CompetitionScoreCalculator.scores(week: week, now: now, workouts: recordedWorkouts, events: events)
            }
            return try await fetchScores(week: week, now: now)
        }

        func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores {
            if failEvidence { throw CompetitionError.unavailable }
            return CompetitionScores(week: week, days: [], activityPoints: points, fiveKSeconds: 1_300, updatedAt: now, strength: strength, previewedEvents: previewedEvents)
        }

        func authenticate(interactive: Bool) async throws {
            self.interactive.append(interactive)
            let action = beforeAuthentication
            beforeAuthentication = nil
            action?()
            if failAuthentication { throw CompetitionError.unavailable }
        }
        func disconnect() {}
        func show(event: CompetitionEvent, challenge: Bool) throws {
            if challenge { openedChallenges += 1 }
        }

        func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
            challengeLoads += 1
            if failChallenge { throw CompetitionError.unavailable }
            let action = beforeChallenge
            beforeChallenge = nil
            await action?()
            try validate()
            return Board(client: self, week: .containing(date), event: .weeklyActivity, challenge: true)
        }

        func board(
            event: CompetitionEvent, previous: Bool, validate: () throws -> Void
        ) async throws -> any CompetitionBoard {
            if failBoardEvent == event { throw URLError(.notConnectedToInternet) }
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
        var challenge = false

        func publishedScore() async throws -> Int? {
            if challenge { return client.delayChallengeReadback ? nil : client.challengePublished }
            if client.failPublishedScore { throw CompetitionError.unavailable }
            return client.published[event]
        }

        func submit(_ score: Int) async throws {
            if challenge {
                client.challengeSent.append(score)
                client.challengePublished = score
                return
            }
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
            if client.failRanking || client.failRankingScope == scope { throw URLError(.notConnectedToInternet) }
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

@Suite("Game Center leaderboard lookup")
@MainActor
struct GameCenterLeaderboardLookupTests {
    @Test("A new participant's unset score is a successful empty lookup")
    func unsetScore() async throws {
        let score = try await CompetitionGameKitLookup.publishedScore {
            throw NSError(domain: GKErrorDomain, code: GKError.Code.scoreNotSet.rawValue)
        }
        #expect(score == nil)
        let existing = try await CompetitionGameKitLookup.publishedScore { 1_300 }
        #expect(existing == 1_300)
    }

    @Test("Account, network and generic errors cannot be interpreted as a missing score",
          arguments: [GKError.Code.notAuthenticated, .communicationsFailure, .appUnlisted, .invalidParameter])
    func failedLookup(code: GKError.Code) async {
        do {
            _ = try await CompetitionGameKitLookup.publishedScore {
                throw NSError(domain: GKErrorDomain, code: code.rawValue)
            }
            Issue.record("A failed Game Center read must not authorize the first score submission")
        } catch {
            #expect((error as NSError).domain == GKErrorDomain)
            #expect((error as NSError).code == code.rawValue)
        }
    }
}

@Suite("Game Center authentication lifecycle")
@MainActor
struct GameCenterAuthenticationTests {
    @Test("An already authenticated player returns immediately and retains the handler")
    func reusesAuthenticatedPlayer() async throws {
        let driver = AuthenticationDriver()
        driver.player = CompetitionPlayer(account: "A", nickname: "DUNE")
        let service = driver.service()
        try await service.authenticate(interactive: true)
        try await service.authenticate(interactive: false)
        #expect(driver.installs == 1)
        #expect(driver.handler != nil)
    }

    @Test("A timed-out wait keeps observing GameKit and accepts a late authenticated player")
    func lateAuthentication() async throws {
        let driver = AuthenticationDriver()
        let service = driver.service(timeout: .milliseconds(10))
        var changes = 0
        service.onPlayerChange = { changes += 1 }
        await #expect(throws: CompetitionError.self) { try await service.authenticate(interactive: false) }
        #expect(driver.handler != nil)
        driver.player = CompetitionPlayer(account: "A", nickname: "DUNE")
        driver.handler?(nil, nil)
        #expect(changes == 1)
        try await service.authenticate(interactive: true)
        #expect(driver.installs == 1)
        let stale = driver.handler
        service.disconnect()
        #expect(driver.handler == nil)
        stale?(nil, nil)
        #expect(changes == 1)
    }

    @Test("A silent sign-in defers the system controller for the next explicit connection")
    func deferredController() async throws {
        let driver = AuthenticationDriver()
        let controller = UIViewController()
        driver.onInstall = { driver.handler?(controller, nil) }
        let service = driver.service()
        await #expect(throws: CompetitionError.self) { try await service.authenticate(interactive: false) }
        #expect(driver.presenter.presented == nil)
        driver.presenter.onPresent = {
            driver.player = CompetitionPlayer(account: "A", nickname: "DUNE")
            driver.handler?(nil, nil)
        }
        try await service.authenticate(interactive: true)
        #expect(driver.installs == 1)
        #expect(driver.presenter.presented === controller)
    }

    @Test("An unpresented login sheet keeps the short timeout and can be retried", arguments: [true, false])
    func failedPresentation(completes: Bool) async throws {
        let driver = AuthenticationDriver()
        let controller = UIViewController()
        driver.onInstall = { driver.handler?(controller, nil) }
        driver.presenter.completesPresentation = completes
        let service = driver.service(timeout: .milliseconds(10))
        await #expect(throws: CompetitionError.self) { try await service.authenticate(interactive: true) }
        #expect(driver.presenter.presented === controller)
        driver.presenter.onPresent = {
            driver.player = CompetitionPlayer(account: "A", nickname: "DUNE")
            driver.handler?(nil, nil)
        }
        try await service.authenticate(interactive: true)
        #expect(driver.installs == 1)
    }

    @MainActor
    private final class AuthenticationDriver {
        var player: CompetitionPlayer?
        var handler: GameCenterCompetitionService.AuthenticationHandler?
        var installs = 0
        var onInstall: (() -> Void)?
        let presenter = RecordingPresenter()

        func service(timeout: Duration = .seconds(1)) -> GameCenterCompetitionService {
            GameCenterCompetitionService(
                playerProvider: { self.player },
                setAuthenticationHandler: { handler in
                    self.handler = handler
                    if handler != nil {
                        self.installs += 1
                        self.onInstall?()
                    }
                },
                presenterProvider: { self.presenter },
                canAuthenticate: { true },
                initialTimeout: timeout
            )
        }
    }

    private final class RecordingPresenter: UIViewController {
        var presented: UIViewController?
        var onPresent: (() -> Void)?
        var completesPresentation = true

        override func present(_ viewControllerToPresent: UIViewController, animated flag: Bool,
                              completion: (() -> Void)? = nil) {
            presented = viewControllerToPresent
            onPresent?()
            if completesPresentation { completion?() }
        }
    }
}
