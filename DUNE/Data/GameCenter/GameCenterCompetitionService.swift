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
    #if DEBUG
    private var inspectedRegularSchedule = false
    #endif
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
        return try await loadBoard(id: id, target: target, previous: previous, validate: validate)
    }

    func challengeBoard(validate: () throws -> Void) async throws -> any CompetitionBoard {
        guard publishingEnabled else { throw CompetitionError.unavailable }
        let week = CompetitionWeek.containing(Date())
        let preseason = week == CompetitionPreseason.week
        let id = preseason ? CompetitionPreseason.challengeLeaderboardID : WeeklyActivityChallenge.leaderboardID
        return try await loadBoard(id: id, target: week, previous: false, validate: validate)
    }

    private func loadBoard(
        id: String, target: CompetitionWeek, previous: Bool, validate: () throws -> Void
    ) async throws -> any CompetitionBoard {
        var observed: GKLeaderboard?
        do {
            try validate()
            #if DEBUG
            await inspectRegularScheduleIfRequested()
            try validate()
            #endif
            guard target.start >= CompetitionPreseason.week.start, target.start <= Date() else {
                throw CompetitionError.unavailable
            }
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: [id])
            try validate()
            var current = boards.first(where: { $0.baseLeaderboardID == id })
            if current == nil {
                // Some GameKit sessions do not return the requested board until
                // loading the game's complete list. Still require the exact ID.
                current = try await GKLeaderboard.loadLeaderboards(IDs: nil).first { $0.baseLeaderboardID == id }
                try validate()
            }
            guard let current else { throw CompetitionError.unavailable }
            observed = current
            let board: GKLeaderboard
            if Self.matches(current, target: target) {
                board = current
            } else {
                guard previous, let start = current.startDate, start > target.start,
                      let earlier = try await current.loadPreviousOccurrence() else {
                    throw CompetitionError.unavailable
                }
                try validate()
                board = earlier
                observed = earlier
            }
            guard board.baseLeaderboardID == id, Self.matches(board, target: target),
                  previous ? target.end <= Date() : target == CompetitionWeek.containing(Date()) else {
                throw CompetitionError.unavailable
            }
            CompetitionGameKitDiagnostic.clear("board", id: id)
            return GameCenterBoard(board: board, week: target, account: GKLocalPlayer.local.gamePlayerID,
                                   publishingEnabled: publishingEnabled)
        } catch {
            CompetitionGameKitDiagnostic.failure("board", id: id, error: error, occurrence: observed)
            throw error
        }
    }

    private static func matches(_ board: GKLeaderboard, target: CompetitionWeek) -> Bool {
        guard board.type == .recurring, let start = board.startDate else { return false }
        return target.matchesOccurrence(start: start, duration: board.duration)
    }

    #if DEBUG
    /// Read-only verification of the effective GameKit schedule before the regular season starts.
    private func inspectRegularScheduleIfRequested() async {
        guard !inspectedRegularSchedule,
              ProcessInfo.processInfo.arguments.contains("--competition-inspect-regular-schedule") else { return }
        inspectedRegularSchedule = true
        let ids = CompetitionEvent.allCases.map(\.leaderboardID) + [WeeklyActivityChallenge.leaderboardID]
        var snapshot: [String: Any] = ["checkedAt": Date()]
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: ids)
            try Task.checkCancellation()
            var occurrences: [String: [String: Any]] = [:]
            for board in boards where ids.contains(board.baseLeaderboardID) {
                var metadata: [String: Any] = ["type": board.type.rawValue, "duration": board.duration]
                metadata["start"] = board.startDate
                metadata["nextStart"] = board.nextStartDate
                occurrences[board.baseLeaderboardID] = metadata
            }
            snapshot["leaderboards"] = occurrences
        } catch {
            let nsError = error as NSError
            snapshot["domain"] = nsError.domain
            snapshot["code"] = nsError.code
        }
        UserDefaults.standard.set(snapshot, forKey: "competition.regularLeaderboardSchedule")
    }
    #endif

}

@MainActor
enum CompetitionGameKitLookup {
    static func publishedScore(_ lookup: () async throws -> Int?) async throws -> Int? {
        do {
            return try await lookup()
        } catch let error as GKError where error.code == .scoreNotSet {
            // The first score has not been set yet. Other errors must propagate,
            // especially when checking a remote score before overwriting it.
            return nil
        }
    }
}

@MainActor
private enum CompetitionGameKitDiagnostic {
    static func failure(_ stage: String, id: String, error: Error, occurrence: GKLeaderboard? = nil) {
        guard !(error is CancellationError) else { return }
        let nsError = error as NSError
        AppLogger.data.error("Competition GameKit \(stage, privacy: .public) \(id, privacy: .public): \(nsError.domain, privacy: .public) \(nsError.code)")
        #if DEBUG
        // Keep a bounded, account-free error record accessible in developer builds.
        // No player identifiers, health values, score values or error userInfo are retained.
        var record: [String: Any] = ["date": Date(), "domain": nsError.domain, "code": nsError.code]
        if let occurrence {
            record["type"] = occurrence.type.rawValue
            record["start"] = occurrence.startDate
            record["duration"] = occurrence.duration
            record["nextStart"] = occurrence.nextStartDate
        }
        UserDefaults.standard.set(record, forKey: key(stage, id: id))
        #endif
    }

    static func clear(_ stage: String, id: String) {
        #if DEBUG
        UserDefaults.standard.removeObject(forKey: key(stage, id: id))
        #endif
    }

    private static func key(_ stage: String, id: String) -> String {
        "competition.gameCenterFailure.\(id).\(stage)"
    }
}

@MainActor
private struct GameCenterBoard: CompetitionBoard {
    let board: GKLeaderboard
    let week: CompetitionWeek
    let account: String
    let publishingEnabled: Bool

    func publishedScore() async throws -> Int? {
        do {
            try Task.checkCancellation()
            let player = GKLocalPlayer.local
            guard player.isAuthenticated, player.gamePlayerID == account else { throw CompetitionError.unavailable }
            // Read this player directly. A range query may not exist before the
            // first participant submits a score to a new recurring leaderboard.
            let score = try await CompetitionGameKitLookup.publishedScore {
                let (local, entries) = try await board.loadEntries(for: [player], timeScope: .allTime)
                guard (local == nil || local?.player.gamePlayerID == account),
                      entries.allSatisfy({ $0.player.gamePlayerID == account }) else { throw CompetitionError.unavailable }
                return (local ?? entries.first)?.score
            }
            try Task.checkCancellation()
            guard player.isAuthenticated, player.gamePlayerID == account else { throw CompetitionError.unavailable }
            CompetitionGameKitDiagnostic.clear("score-read", id: board.baseLeaderboardID)
            return score
        } catch {
            CompetitionGameKitDiagnostic.failure("score-read", id: board.baseLeaderboardID, error: error)
            throw error
        }
    }

    func submit(_ score: Int) async throws {
        do {
            try Task.checkCancellation()
            guard publishingEnabled,
                  GKLocalPlayer.local.isAuthenticated, GKLocalPlayer.local.gamePlayerID == account,
                  UIDevice.current.userInterfaceIdiom == .phone,
                  week == CompetitionWeek.containing(Date()) else { throw CompetitionError.unavailable }
            try await board.submitScore(score, context: 0, player: GKLocalPlayer.local)
            CompetitionGameKitDiagnostic.clear("submit", id: board.baseLeaderboardID)
        } catch {
            CompetitionGameKitDiagnostic.failure("submit", id: board.baseLeaderboardID, error: error)
            throw error
        }
    }

    func ranking(scope: CompetitionScope, validate: () throws -> Void) async throws -> CompetitionRanking {
        let filter: GKLeaderboard.PlayerScope = scope == .world ? .global : .friendsOnly
        let stage = scope == .world ? "world" : "friends"
        let loaded: (GKLeaderboard.Entry?, [GKLeaderboard.Entry], Int)
        do {
            try validate()
            loaded = try await board.loadEntries(for: filter, timeScope: .allTime, range: NSRange(location: 1, length: 5))
            try validate()
            CompetitionGameKitDiagnostic.clear(stage, id: board.baseLeaderboardID)
        } catch {
            CompetitionGameKitDiagnostic.failure(stage, id: board.baseLeaderboardID, error: error)
            throw error
        }
        let (local, leaders, count) = loaded
        var entries = leaders
        if let rank = local?.rank, rank > 3, rank <= count {
            let start = rank - 2
            let range = NSRange(location: start, length: min(5, count - start + 1))
            do {
                let (_, neighbors, _) = try await board.loadEntries(for: filter, timeScope: .allTime, range: range)
                try validate()
                entries += neighbors
                CompetitionGameKitDiagnostic.clear("\(stage)-neighbors", id: board.baseLeaderboardID)
            } catch {
                try validate()
                CompetitionGameKitDiagnostic.failure("\(stage)-neighbors", id: board.baseLeaderboardID, error: error)
            }
        } else {
            CompetitionGameKitDiagnostic.clear("\(stage)-neighbors", id: board.baseLeaderboardID)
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
