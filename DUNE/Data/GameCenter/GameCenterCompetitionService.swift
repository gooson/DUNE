import CryptoKit
import GameKit
import UIKit

@MainActor
final class GameCenterCompetitionService: CompetitionClient {
    static var productionPublishingEnabled: Bool {
        booleanFlag("DUNEGameCenterCompetitionPublishingEnabled")
    }

    private static func booleanFlag(_ key: String) -> Bool {
        guard let flag = Bundle.main.object(forInfoDictionaryKey: key) as? NSNumber,
              CFGetTypeID(flag) == CFBooleanGetTypeID() else { return false }
        return flag.boolValue
    }

    private var publishingEnabled: Bool { Self.productionPublishingEnabled }

    typealias AuthenticationHandler = @MainActor (UIViewController?, Error?) -> Void

    private let playerProvider: () -> CompetitionPlayer?
    private let setAuthenticationHandler: (AuthenticationHandler?) -> Void
    private let presenterProvider: () -> UIViewController?
    private let canAuthenticate: () -> Bool
    private let initialTimeout: Duration
    private weak var authenticationController: UIViewController?
    private var pendingController: UIViewController?
    private var authentication: CheckedContinuation<Void, Error>?
    private var attempt: UUID?
    private var handlerID: UUID?
    private var needsNewHandler = false
    private var interactive = false
    private var timeout: Task<Void, Never>?
    var onPlayerChange: (() -> Void)?

    convenience init() {
        self.init(
            playerProvider: { Self.currentPlayer },
            setAuthenticationHandler: { handler in
                if let handler {
                    GKLocalPlayer.local.authenticateHandler = { controller, error in
                        Task { @MainActor in handler(controller, error) }
                    }
                } else {
                    GKLocalPlayer.local.authenticateHandler = nil
                }
            },
            presenterProvider: { Self.presenter },
            canAuthenticate: {
                let process = ProcessInfo.processInfo
                return !process.arguments.contains("--uitesting")
                    && !process.arguments.contains("--healthkit-permission-uitest")
                    && process.environment["XCTestConfigurationFilePath"] == nil
            }
        )
    }

    init(
        playerProvider: @escaping () -> CompetitionPlayer?,
        setAuthenticationHandler: @escaping (AuthenticationHandler?) -> Void,
        presenterProvider: @escaping () -> UIViewController?,
        canAuthenticate: @escaping () -> Bool,
        initialTimeout: Duration = .seconds(15)
    ) {
        self.playerProvider = playerProvider
        self.setAuthenticationHandler = setAuthenticationHandler
        self.presenterProvider = presenterProvider
        self.canAuthenticate = canAuthenticate
        self.initialTimeout = initialTimeout
    }

    var player: CompetitionPlayer? { playerProvider() }

    private static var currentPlayer: CompetitionPlayer? {
        let local = GKLocalPlayer.local
        guard local.isAuthenticated, local.scopedIDsArePersistent(), !local.gamePlayerID.isEmpty else { return nil }
        // An opaque local key associates consent with this account without recording the player ID.
        let key = Data(SHA256.hash(data: Data(local.gamePlayerID.utf8))).base64EncodedString()
        return CompetitionPlayer(account: key, nickname: local.displayName)
    }

    func authenticate(interactive: Bool) async throws {
        guard canAuthenticate(), attempt == nil else { throw CompetitionError.unavailable }
        try Task.checkCancellation()
        // An initialized, currently authenticated player already has a live GameKit session.
        if handlerID != nil, player != nil { return }
        let token = UUID()
        attempt = token
        self.interactive = interactive
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                authentication = continuation
                armTimeout(initialTimeout, token: token)
                if let pendingController {
                    handleAuthentication(controller: pendingController)
                } else if handlerID == nil || needsNewHandler {
                    installHandler()
                    if attempt == token, player != nil { finish(.success(())) }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                if self?.attempt == token { self?.abandonAttempt(CancellationError()) }
            }
        }
    }

    private func installHandler() {
        let id = UUID()
        handlerID = id
        needsNewHandler = false
        setAuthenticationHandler { [weak self] controller, _ in
            guard let self, handlerID == id else { return }
            handleAuthentication(controller: controller)
        }
    }

    private func handleAuthentication(controller: UIViewController?) {
        if let controller {
            if authenticationController != nil { return }
            pendingController = controller
            if let token = attempt {
                if interactive, let presenter = presenterProvider() {
                    authenticationController = controller
                    armTimeout(initialTimeout, token: token)
                    presenter.present(controller, animated: true) { [weak self, weak controller] in
                        guard let self, let controller, attempt == token,
                              authenticationController === controller else { return }
                        guard controller.presentingViewController != nil else {
                            authenticationController = nil
                            finish(.failure(CompetitionError.unavailable))
                            return
                        }
                        pendingController = nil
                        // Extend the wait only after UIKit confirms the sign-in sheet.
                        armTimeout(.seconds(120), token: token)
                    }
                } else {
                    finish(.failure(CompetitionError.unavailable))
                }
            }
        } else {
            pendingController = nil
            authenticationController = nil
            needsNewHandler = player == nil
            finish(needsNewHandler ? .failure(CompetitionError.unavailable) : .success(()))
        }
        onPlayerChange?()
    }

    private func armTimeout(_ duration: Duration, token: UUID) {
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            guard let self, attempt == token else { return }
            abandonAttempt(CompetitionError.unavailable)
        }
    }

    private func abandonAttempt(_ error: Error) {
        if let controller = authenticationController, controller.presentingViewController != nil {
            pendingController = nil
            controller.dismiss(animated: true)
        }
        authenticationController = nil
        needsNewHandler = pendingController == nil
        finish(.failure(error))
    }

    private func finish(_ result: Result<Void, Error>) {
        let continuation = authentication
        authentication = nil
        attempt = nil
        timeout?.cancel()
        timeout = nil
        continuation?.resume(with: result)
    }

    private static var presenter: UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
        var host = scene?.keyWindow?.rootViewController
        while let presented = host?.presentedViewController { host = presented }
        guard let host, host.viewIfLoaded?.window != nil,
              !host.isBeingDismissed, !host.isBeingPresented else { return nil }
        return host
    }

    func disconnect() {
        if handlerID != nil {
            handlerID = nil
            setAuthenticationHandler(nil)
        }
        pendingController = nil
        abandonAttempt(CancellationError())
    }

    func isOffline(_ error: Error) -> Bool {
        if let gameError = error as? GKError {
            return gameError.code == .communicationsFailure || gameError.code == .connectionTimeout
        }
        return error is URLError
    }

    func show(event: CompetitionEvent, challenge: Bool) throws {
        let access = GKAccessPoint.shared
        let date = Date()
        guard player != nil, !access.isPresentingGameCenter, date >= CompetitionPreseason.week.start else {
            throw CompetitionError.unavailable
        }
        let preseason = CompetitionWeek.containing(date) == CompetitionPreseason.week
        if challenge {
            guard publishingEnabled, event == .weeklyActivity,
                  !GKLocalPlayer.local.isMultiplayerGamingRestricted else {
                throw CompetitionError.unavailable
            }
            let definition = preseason ? CompetitionPreseason.challengeDefinitionID : WeeklyActivityChallenge.definitionID
            access.trigger(challengeDefinitionID: definition, handler: nil)
        } else {
            let id = preseason ? CompetitionPreseason.leaderboardID(for: event) : event.leaderboardID
            access.trigger(leaderboardID: id, playerScope: .global, timeScope: .allTime, handler: nil)
        }
    }

    func board(
        event: CompetitionEvent, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        let current = CompetitionWeek.containing(Date())
        let target = previous ? CompetitionWeek.containing(current.start.addingTimeInterval(-1)) : current
        let preseason = target == CompetitionPreseason.week
        let id = preseason ? CompetitionPreseason.leaderboardID(for: event) : event.leaderboardID
        return try await loadBoard(id: id, target: target, preseason: preseason, previous: previous, validate: validate)
    }

    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
        guard publishingEnabled else { throw CompetitionError.unavailable }
        let week = CompetitionWeek.containing(Date())
        let preseason = week == CompetitionPreseason.week
        let id = preseason ? CompetitionPreseason.challengeLeaderboardID : WeeklyActivityChallenge.leaderboardID
        return try await loadBoard(id: id, target: week, preseason: preseason, previous: false, validate: validate)
    }

    private func loadBoard(
        id: String, target: CompetitionWeek, preseason: Bool, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        try validate()
        guard target.start >= CompetitionPreseason.week.start, target.start <= Date() else {
            throw CompetitionError.unavailable
        }
        let boards = try await GKLeaderboard.loadLeaderboards(IDs: [id])
        try validate()
        guard let current = boards.first(where: { $0.baseLeaderboardID == id }) else {
            throw CompetitionError.unavailable
        }
        let board: GKLeaderboard
        if Self.week(of: current, preseason: preseason) == target {
            board = current
        } else {
            guard previous, let start = current.startDate, start > target.start,
                  let earlier = try await current.loadPreviousOccurrence() else {
                throw CompetitionError.unavailable
            }
            try validate()
            board = earlier
        }
        guard board.baseLeaderboardID == id, Self.week(of: board, preseason: preseason) == target,
              previous ? target.end <= Date() : target == CompetitionWeek.containing(Date()) else {
            throw CompetitionError.unavailable
        }
        return GameCenterBoard(board: board, week: target, account: GKLocalPlayer.local.gamePlayerID,
                               publishingEnabled: publishingEnabled)
    }

    private static func week(of board: GKLeaderboard, preseason: Bool) -> CompetitionWeek? {
        guard board.type == .recurring, let start = board.startDate else { return nil }
        if preseason {
            return CompetitionPreseason.weekForOccurrence(start: start, duration: board.duration, nextStart: board.nextStartDate)
        }
        let week = CompetitionWeek.containing(start)
        guard week != CompetitionPreseason.week, week.start == start, board.duration == CompetitionWeek.duration,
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
