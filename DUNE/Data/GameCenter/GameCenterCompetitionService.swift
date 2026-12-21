import CryptoKit
import GameKit
import StoreKit
import UIKit

@MainActor
final class GameCenterCompetitionService: CompetitionClient {
    static var productionPublishingEnabled: Bool {
        booleanFlag("DUNEGameCenterCompetitionPublishingEnabled")
    }

    static var testPublishingConfigured: Bool {
        !productionPublishingEnabled && booleanFlag("DUNEGameCenterCompetitionTestPublishingEnabled")
    }

    private static func booleanFlag(_ key: String) -> Bool {
        guard let flag = Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber,
              CFGetTypeID(flag) == CFBooleanGetTypeID() else { return false }
        return flag.boolValue
    }

    private var testPublishingAuthorized = false

    private var publishingEnabled: Bool {
        Self.productionPublishingEnabled || testPublishingAuthorized
    }

    private var usesEarlyTestBoards: Bool {
        CompetitionTestSeason.usesTestBoards(at: Date(), verifiedTestInstall: testPublishingAuthorized)
    }

    static func allowsTestPublishing(configured: Bool, verifiedSandbox: Bool, bundleMatches: Bool) -> Bool {
        configured && verifiedSandbox && bundleMatches
    }

    /// Only a signed sandbox installation for this app can enable the test build's live submission.
    func preparePublishing() async -> Bool {
        if publishingEnabled { return true }
        guard Self.testPublishingConfigured else { return false }
        do {
            guard case .verified(let transaction) = try await AppTransaction.shared,
                  let bundleID = Bundle.main.bundleIdentifier else { return false }
            testPublishingAuthorized = Self.allowsTestPublishing(
                configured: Self.testPublishingConfigured,
                verifiedSandbox: transaction.environment == .sandbox,
                bundleMatches: transaction.bundleID == bundleID
            )
            return testPublishingAuthorized
        } catch {
            return false
        }
    }

    private weak var authenticationController: UIViewController?
    private var authentication: CheckedContinuation<Void, Error>?
    private var attempt: UUID?
    var onPlayerChange: (() -> Void)?

    var player: CompetitionPlayer? {
        let local = GKLocalPlayer.local
        guard local.isAuthenticated, local.scopedIDsArePersistent(), !local.gamePlayerID.isEmpty else { return nil }
        // An opaque local key associates consent with this account without recording the player ID.
        let key = Data(SHA256.hash(data: Data(local.gamePlayerID.utf8))).base64EncodedString()
        return CompetitionPlayer(account: key, nickname: local.displayName)
    }

    func authenticate(interactive: Bool) async throws {
        let process = ProcessInfo.processInfo
        guard !process.arguments.contains("--uitesting"),
              !process.arguments.contains("--healthkit-permission-uitest"),
              process.environment["XCTestConfigurationFilePath"] == nil,
              authentication == nil else { throw CompetitionError.unavailable }
        let token = UUID()
        attempt = token
        let timeout = Task { @MainActor [weak self] in
            try await Task.sleep(for: .seconds(interactive ? 120 : 15))
            guard let self, attempt == token, authentication != nil else { return }
            disconnect()
        }
        defer { timeout.cancel() }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { continuation in
                authentication = continuation
                GKLocalPlayer.local.authenticateHandler = { [weak self] controller, error in
                    Task { @MainActor [weak self] in
                        guard let self, attempt == token else { return }
                        guard authentication != nil else {
                            onPlayerChange?()
                            return
                        }
                        if interactive, let controller, let presenter = Self.presenter {
                            authenticationController = controller
                            presenter.present(controller, animated: true)
                            return
                        }
                        authenticationController = nil
                        let result = authentication
                        authentication = nil
                        if controller == nil, error == nil, player != nil {
                            result?.resume()
                        } else {
                            result?.resume(throwing: CompetitionError.unavailable)
                        }
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                if self?.attempt == token { self?.disconnect() }
            }
        }
    }

    private static var presenter: UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
        var host = scene?.keyWindow?.rootViewController
        while let presented = host?.presentedViewController { host = presented }
        return host?.isBeingDismissed == false ? host : nil
    }

    func disconnect() {
        guard attempt != nil else { return }
        attempt = nil
        GKLocalPlayer.local.authenticateHandler = nil
        authenticationController?.dismiss(animated: true)
        authenticationController = nil
        authentication?.resume(throwing: CancellationError())
        authentication = nil
    }

    func isOffline(_ error: Error) -> Bool {
        if let gameError = error as? GKError {
            return gameError.code == .communicationsFailure || gameError.code == .connectionTimeout
        }
        return error is URLError
    }

    func show(event: CompetitionEvent, challenge: Bool) throws {
        let access = GKAccessPoint.shared
        guard player != nil, !access.isPresentingGameCenter else { throw CompetitionError.unavailable }
        if challenge {
            guard publishingEnabled, event == .weeklyActivity,
                  !GKLocalPlayer.local.isMultiplayerGamingRestricted else {
                throw CompetitionError.unavailable
            }
            let definition = usesEarlyTestBoards ? CompetitionTestSeason.challengeDefinitionID : WeeklyActivityChallenge.definitionID
            access.trigger(challengeDefinitionID: definition, handler: nil)
        } else {
            let id = usesEarlyTestBoards ? CompetitionTestSeason.leaderboardID(for: event) : event.leaderboardID
            access.trigger(leaderboardID: id, playerScope: .global, timeScope: .allTime, handler: nil)
        }
    }

    func board(
        event: CompetitionEvent, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        let testing = usesEarlyTestBoards
        let id = testing ? CompetitionTestSeason.leaderboardID(for: event) : event.leaderboardID
        return try await loadBoard(id: id, previous: previous, testing: testing, validate: validate)
    }

    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
        guard publishingEnabled else { throw CompetitionError.unavailable }
        let testing = usesEarlyTestBoards
        let id = testing ? CompetitionTestSeason.challengeLeaderboardID : WeeklyActivityChallenge.leaderboardID
        return try await loadBoard(id: id, previous: false, testing: testing, validate: validate)
    }

    private func loadBoard(
        id: String, previous: Bool, testing: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        try validate()
        if testing, previous || Date() < CompetitionTestSeason.serverStart { throw CompetitionError.unavailable }
        let boards = try await GKLeaderboard.loadLeaderboards(IDs: [id])
        try validate()
        guard let current = boards.first(where: { $0.baseLeaderboardID == id }),
              Self.week(of: current, testing: testing) == CompetitionWeek.containing(Date()) else {
            throw CompetitionError.unavailable
        }

        let board: GKLeaderboard
        if previous {
            guard let earlier = try await current.loadPreviousOccurrence() else { throw CompetitionError.unavailable }
            try validate()
            board = earlier
        } else {
            board = current
        }
        guard board.baseLeaderboardID == id, let week = Self.week(of: board, testing: testing),
              !previous || week.end <= Date() else { throw CompetitionError.unavailable }
        return GameCenterBoard(board: board, week: week, account: GKLocalPlayer.local.gamePlayerID,
                               publishingEnabled: publishingEnabled)
    }

    private static func week(of board: GKLeaderboard, testing: Bool) -> CompetitionWeek? {
        guard board.type == .recurring, let start = board.startDate else { return nil }
        if testing {
            return CompetitionTestSeason.weekForOccurrence(
                start: start, duration: board.duration, nextStart: board.nextStartDate,
                challenge: board.baseLeaderboardID == CompetitionTestSeason.challengeLeaderboardID
            )
        }
        let week = CompetitionWeek.containing(start)
        guard week.start == start, board.duration == week.end.timeIntervalSince(start),
              board.nextStartDate == nil || board.nextStartDate == week.end else { return nil }
        return week
    }
}

@MainActor
private struct GameCenterBoard: CompetitionBoard {
    let board: GKLeaderboard
    let week: CompetitionWeek
    let account: String
    let publishingEnabled: Bool

    func publishedScore() async throws -> Int? {
        try Task.checkCancellation()
        guard GKLocalPlayer.local.gamePlayerID == account else { throw CompetitionError.unavailable }
        let (entry, _, _) = try await board.loadEntries(
            for: .global, timeScope: .allTime, range: NSRange(location: 1, length: 1)
        )
        guard GKLocalPlayer.local.gamePlayerID == account,
              entry == nil || entry?.player.gamePlayerID == account else { throw CompetitionError.unavailable }
        return entry?.score
    }

    func submit(_ score: Int) async throws {
        try Task.checkCancellation()
        guard publishingEnabled,
              GKLocalPlayer.local.isAuthenticated, GKLocalPlayer.local.gamePlayerID == account,
              UIDevice.current.userInterfaceIdiom == .phone,
              week == CompetitionWeek.containing(Date()) else { throw CompetitionError.unavailable }
        try await board.submitScore(score, context: 0, player: GKLocalPlayer.local)
    }

    func ranking(scope: CompetitionScope, validate: () throws -> Void) async throws -> CompetitionRanking {
        try validate()
        let filter: GKLeaderboard.PlayerScope = scope == .world ? .global : .friendsOnly
        let (local, leaders, count) = try await board.loadEntries(
            for: filter, timeScope: .allTime, range: NSRange(location: 1, length: 5)
        )
        try validate()
        var entries = leaders
        if let rank = local?.rank, rank > 3, rank <= count {
            let (_, neighbors, _) = try await board.loadEntries(
                for: filter, timeScope: .allTime, range: NSRange(location: rank - 2, length: 5)
            )
            try validate()
            entries += neighbors
        }

        // Only the ordering and nicknames leave this adapter. Keep ties in Game Center order.
        var seen: Set<String> = []
        func row(_ entry: GKLeaderboard.Entry) -> CompetitionRank {
            let mine = entry.player.gamePlayerID == account
            return CompetitionRank(
                id: mine ? "local" : UUID().uuidString,
                nickname: entry.player.displayName,
                score: entry.score, rank: entry.rank, isLocalPlayer: mine
            )
        }
        return CompetitionRanking(
            entries: entries.filter { seen.insert($0.player.gamePlayerID).inserted }.map(row),
            localEntry: local.map(row), totalCount: count, updatedAt: Date(), week: week
        )
    }
}
