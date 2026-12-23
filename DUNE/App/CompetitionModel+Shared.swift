import UIKit

extension CompetitionModel {
    static let shared: CompetitionModel = {
        let phone = UIDevice.current.userInterfaceIdiom == .phone && !ProcessInfo.processInfo.isiOSAppOnMac
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--competition-fixture") {
            return .fixture(phone: phone, arguments: arguments)
        }
        #endif
        let client = GameCenterCompetitionService()
        return CompetitionModel(
            client: client,
            evidence: CompetitionEvidenceService(),
            store: CompetitionParticipationStore(directory: .applicationSupportDirectory.appending(path: "Competition")),
            canSubmit: phone, publicationAvailable: GameCenterCompetitionService.productionPublishingEnabled,
            reminderScheduler: CompetitionReminderScheduler.shared
        )
    }()
}

#if DEBUG
extension CompetitionModel {
    fileprivate static func fixture(phone: Bool, arguments: [String]) -> CompetitionModel {
        let client = CompetitionFixture(arguments: arguments)
        let persistentReminders = arguments.contains("--competition-reminders-persist")
        let persistentSession = arguments.contains("--competition-session-persist")
        let fixtureDefaults = persistentSession ? UserDefaults(suiteName: "dune.competition.fixture.session")
            : persistentReminders ? UserDefaults(suiteName: "dune.competition.fixture.reminders") : nil
        let directory = fixtureDefaults != nil
            ? URL.applicationSupportDirectory.appending(path: persistentSession ? "CompetitionFixtureSession" : "CompetitionFixtureReminders") : nil
        let store = CompetitionParticipationStore(directory: directory, defaults: fixtureDefaults ?? .standard)
        if arguments.contains("--competition-reminders-reset") || arguments.contains("--competition-session-reset") {
            store.rememberedAccount = nil
            try? store.save(nil)
        }
        let connected = arguments.contains("--competition-connected")
        let reconnect = arguments.contains("--competition-reconnect")
        let available = !arguments.contains("--competition-publication-disabled")
        if connected, phone, available, store.state == nil, let account = client.player?.account {
            try? store.save(CompetitionParticipation(
                account: account, events: Set(CompetitionEvent.allCases),
                challengeEnabled: !arguments.contains("--competition-no-challenge")
            ))
        }
        if connected, reconnect { store.rememberedAccount = client.player?.account }
        let model = CompetitionModel(
            client: client, evidence: client, store: store, canSubmit: phone, publicationAvailable: available,
            reminderScheduler: CompetitionReminderFixture(denied: arguments.contains("--competition-reminder-denied"))
        )
        if connected, !reconnect {
            Task {
                if phone && available { await model.refreshIfParticipating() } else { await model.connect() }
            }
        }
        return model
    }
}

@MainActor
private final class CompetitionReminderFixture: CompetitionReminderScheduling {
    let denied: Bool
    init(denied: Bool) { self.denied = denied }
    func authorization() async -> CompetitionReminderAuthorization { denied ? .denied : .authorized }
    func requestAuthorization() async -> CompetitionReminderAuthorization { await authorization() }
    func schedule() async {}
    func cancel() {}
}

/// This client has no GameKit or HealthKit dependencies. Only installed for the explicit UI fixture.
@MainActor
private final class CompetitionFixture: CompetitionClient, CompetitionEvidenceFetching {
    let arguments: [String]
    let player: CompetitionPlayer? = CompetitionPlayer(account: "fixture", nickname: "DUNE")
    var onPlayerChange: (() -> Void)?
    private var waiting: CheckedContinuation<Void, Error>?
    private var waitedToReconnect = false

    init(arguments: [String]) { self.arguments = arguments }

    func authenticate(interactive: Bool) async throws {
        if arguments.contains("--competition-unavailable") { throw CompetitionError.unavailable }
        if arguments.contains("--competition-reconnect") {
            if !interactive { throw CompetitionError.unavailable }
            if !waitedToReconnect {
                waitedToReconnect = true
                try await withCheckedThrowingContinuation { waiting = $0 }
            }
        }
        if arguments.contains("--competition-connecting") {
            try await withCheckedThrowingContinuation { waiting = $0 }
        }
    }

    func disconnect() {
        waiting?.resume(throwing: CancellationError())
        waiting = nil
    }
    func show(event: CompetitionEvent, challenge: Bool) throws { throw CompetitionError.unavailable }

    nonisolated func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores {
        let empty = arguments.contains("--competition-empty")
        let days = zip(week.scoringDays, [100, 80, 100, 60, 100, 0, 0]).map { day, value in
            CompetitionDay(
                date: day.start,
                points: empty || value == 0 ? nil : value,
                activeMinutes: empty || value == 0 ? nil : value * 30 / 100
            )
        }
        return CompetitionScores(
            week: week, days: days, activityPoints: empty ? nil : 440,
            fiveKSeconds: empty ? nil : 1_420, updatedAt: now
        )
    }

    func board(
        event: CompetitionEvent, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        try validate()
        if arguments.contains("--competition-offline") { throw URLError(.notConnectedToInternet) }
        return FixtureBoard(
            week: .containing(Date().addingTimeInterval(previous ? -604_800 : 0)),
            client: self, event: event, previous: previous, empty: arguments.contains("--competition-empty")
        )
    }

    private var published: [CompetitionEvent: Int] = [:]
    private var bestChallengeScore: Int?

    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
        try validate()
        if arguments.contains("--competition-offline") { throw URLError(.notConnectedToInternet) }
        return FixtureBoard(
            week: .containing(Date()), client: self, event: .weeklyActivity,
            previous: false, empty: false, challenge: true
        )
    }

    private struct FixtureBoard: CompetitionBoard {
        let week: CompetitionWeek
        let client: CompetitionFixture
        let event: CompetitionEvent
        let previous: Bool
        let empty: Bool
        var challenge = false

        func publishedScore() async throws -> Int? {
            challenge ? client.bestChallengeScore : client.published[event]
        }
        func submit(_ score: Int) async throws {
            if challenge {
                client.bestChallengeScore = max(client.bestChallengeScore ?? 0, score)
            } else {
                client.published[event] = score
            }
        }

        func ranking(scope: CompetitionScope, validate: () throws -> Void) async throws -> CompetitionRanking {
            try validate()
            if scope == .friends, client.arguments.contains("--competition-friends-unavailable") {
                throw CompetitionError.unavailable
            }
            let world = scope == .world
            let rank = world ? (previous ? 12 : 8) : 3
            let places = world ? [1, 2, 3, rank - 1, rank, rank + 1] : [1, 2, 3, 4, 5]
            let names = ["Nori", "Sable", "Reef", "Luna", "Echo", "Rin"]
            let rows = zip(places, names).map { place, name in
                let mine = place == rank
                let points = (previous ? 410 : 440) + (rank - place) * 20
                let seconds = (previous ? 1_453 : 1_420) + (place - rank) * 16
                return CompetitionRank(
                    id: String(place), nickname: mine ? "DUNE" : name, score: event == .weeklyActivity ? points : seconds,
                    rank: place, isLocalPlayer: mine
                )
            }
            return CompetitionRanking(
                entries: empty ? [] : rows, localEntry: empty ? nil : rows.first(where: \.isLocalPlayer),
                totalCount: empty ? 0 : (world ? 284 : 5), updatedAt: Date(), week: week
            )
        }
    }
}
#endif
