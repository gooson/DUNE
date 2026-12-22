import Foundation

enum CompetitionReminderAuthorization { case authorized, denied, undetermined }

@MainActor
protocol CompetitionReminderScheduling {
    func authorization() async -> CompetitionReminderAuthorization
    func requestAuthorization() async -> CompetitionReminderAuthorization
    func schedule() async
    func cancel()
}

enum CompetitionScope: Hashable, Sendable {
    case world, friends
}

struct CompetitionRank: Identifiable, Hashable, Sendable {
    let id: String
    let nickname: String
    let score: Int
    let rank: Int
    let isLocalPlayer: Bool
}

struct CompetitionRanking: Sendable {
    let entries: [CompetitionRank]
    let localEntry: CompetitionRank?
    let totalCount: Int
    let updatedAt: Date
    let week: CompetitionWeek
}

struct CompetitionPlayer: Equatable, Sendable {
    let account: String
    let nickname: String
}

enum CompetitionError: Error {
    case unavailable
}

enum WeeklyActivityChallenge {
    static let leaderboardID = "dune.activity.weekly.challenge.score.v1"
    static let definitionID = "dune.activity.weekly.challenge.v1"
}

/// Each instance represents one immutable occurrence, never a moving leaderboard ID.
@MainActor
protocol CompetitionBoard {
    var week: CompetitionWeek { get }
    func publishedScore() async throws -> Int?
    func submit(_ score: Int) async throws
    func ranking(scope: CompetitionScope, validate: () throws -> Void) async throws -> CompetitionRanking
}

@MainActor
protocol CompetitionClient: AnyObject {
    var player: CompetitionPlayer? { get }
    var onPlayerChange: (() -> Void)? { get set }
    func authenticate(interactive: Bool) async throws
    func disconnect()
    func isOffline(_ error: Error) -> Bool
    func board(
        event: CompetitionEvent, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard
    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard
    func show(event: CompetitionEvent, challenge: Bool) throws
}

extension CompetitionClient {
    func isOffline(_ error: Error) -> Bool { error is URLError }
}

struct CompetitionParticipation: Codable {
    struct Receipt: Codable, Equatable {
        let start: Date
        let score: Int
    }

    var account: String
    var events: Set<CompetitionEvent>
    var receipts: [String: Receipt] = [:]
    var challengeEnabled: Bool = false
    var remindersEnabled: Bool = false
}

extension CompetitionParticipation {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        account = try values.decode(String.self, forKey: .account)
        events = try values.decode(Set<CompetitionEvent>.self, forKey: .events)
        receipts = try values.decode([String: Receipt].self, forKey: .receipts)
        // Participation saved before the separate Best Score board is not duel consent.
        challengeEnabled = try values.decodeIfPresent(Bool.self, forKey: .challengeEnabled) ?? false
        remindersEnabled = try values.decodeIfPresent(Bool.self, forKey: .remindersEnabled) ?? false
    }
}

@MainActor
protocol CompetitionParticipationStoring: AnyObject {
    var state: CompetitionParticipation? { get }
    var rememberedAccount: String? { get set }
    func save(_ value: CompetitionParticipation?) throws
}
