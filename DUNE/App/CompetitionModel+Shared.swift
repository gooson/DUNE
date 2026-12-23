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
                account: account, events: arguments.contains("--competition-iron-unjoined")
                    ? [.weeklyActivity, .fiveK] : Set(CompetitionEvent.allCases),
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
        let specifications: [(String, Double, Int, Int)] = [
            ("레그 프레스", 100, 8, 3), ("랫 풀다운", 50, 10, 4), ("벤치 프레스", 50, 8, 3)
        ]
        let contributions: [CompetitionStrengthScore.Contribution] = empty ? [] : specifications.enumerated().map { index, specification in
            let date = min(week.scoringDays[min(index, week.scoringDays.count - 1)].start, now)
            return CompetitionStrengthScore.Contribution(
                id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index))),
                date: date, exerciseName: specification.0,
                sets: (0..<specification.3).map { set in
                    .init(id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, UInt8(index), UInt8(set))),
                          weightKg: specification.1, reps: specification.2)
                }
            )
        }
        return CompetitionScores(
            week: week, days: days, activityPoints: empty ? nil : 440,
            fiveKSeconds: empty ? nil : 1_420, updatedAt: now,
            strength: CompetitionScoreCalculator.strengthScore(week: week, now: now, records: contributions)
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
            let rank = event == .ironTotal ? (world ? 3 : 2) : (world ? (previous ? 12 : 8) : 3)
            let places = event == .ironTotal ? Array(1...5) : (world ? [1, 2, 3, rank - 1, rank, rank + 1] : [1, 2, 3, 4, 5])
            let names = ["Nori", "Sable", "Reef", "Luna", "Echo", "Rin"]
            let rows = zip(places, names).map { place, name in
                let mine = place == rank
                let points = (previous ? 410 : 440) + (rank - place) * 20
                let seconds = (previous ? 1_453 : 1_420) + (place - rank) * 16
                let totals = previous ? (world ? [14_600, 13_860, 10_500, 9_400, 8_600] : [13_860, 10_500, 9_400, 8_600, 8_000])
                    : (world ? [8_260, 6_420, 5_600, 5_240, 4_780] : [6_420, 5_600, 4_780, 4_320, 4_000])
                let kilograms = event == .ironTotal ? totals[place - 1] : 0
                let score = switch event {
                case .weeklyActivity: points
                case .fiveK: seconds
                case .ironTotal: kilograms
                }
                return CompetitionRank(
                    id: String(place), nickname: mine ? "DUNE" : name, score: score,
                    rank: place, isLocalPlayer: mine
                )
            }
            let publishedIron = event != .ironTotal || !client.arguments.contains("--competition-iron-unjoined") || client.published[event] != nil
            let visibleRows = publishedIron ? rows : rows.filter { !$0.isLocalPlayer }
            return CompetitionRanking(
                entries: empty ? [] : visibleRows, localEntry: empty ? nil : visibleRows.first(where: \.isLocalPlayer),
                totalCount: empty ? 0 : (world ? 284 : 5), updatedAt: Date(), week: week
            )
        }
    }
}
#endif
