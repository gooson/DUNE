import CryptoKit
import GameKit
import UIKit

@MainActor
final class GameCenterCompetitionService: CompetitionClient {
    static var publishingEnabled: Bool {
        let key = "DUNEGameCenterCompetitionPublishingEnabled"
        guard let flag = Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber,
              CFGetTypeID(flag) == CFBooleanGetTypeID() else { return false }
        return flag.boolValue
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
            guard Self.publishingEnabled, event == .weeklyActivity,
                  !GKLocalPlayer.local.isMultiplayerGamingRestricted else {
                throw CompetitionError.unavailable
            }
            access.trigger(challengeDefinitionID: WeeklyActivityChallenge.definitionID, handler: nil)
        } else {
            access.trigger(leaderboardID: event.leaderboardID, playerScope: .global, timeScope: .allTime, handler: nil)
        }
    }

    func board(
        event: CompetitionEvent, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        try await loadBoard(id: event.leaderboardID, previous: previous, validate: validate)
    }

    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
        guard Self.publishingEnabled else { throw CompetitionError.unavailable }
        return try await loadBoard(id: WeeklyActivityChallenge.leaderboardID, previous: false, validate: validate)
    }

    private func loadBoard(
        id: String, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        try validate()
        let boards = try await GKLeaderboard.loadLeaderboards(IDs: [id])
        try validate()
        guard let current = boards.first(where: { $0.baseLeaderboardID == id }),
              Self.week(of: current) == CompetitionWeek.containing(Date()) else {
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
        guard board.baseLeaderboardID == id, let week = Self.week(of: board),
              !previous || week.end <= Date() else { throw CompetitionError.unavailable }
        return GameCenterBoard(board: board, week: week, account: GKLocalPlayer.local.gamePlayerID)
    }

    private static func week(of board: GKLeaderboard) -> CompetitionWeek? {
        guard board.type == .recurring, let start = board.startDate else { return nil }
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
        guard GameCenterCompetitionService.publishingEnabled,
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
