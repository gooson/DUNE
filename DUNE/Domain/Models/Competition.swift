import Foundation

enum CompetitionEvent: String, CaseIterable, Codable, Hashable, Sendable {
    case weeklyActivity, fiveK

    var leaderboardID: String {
        switch self {
        case .weeklyActivity: "dune.activity.weekly.v1"
        case .fiveK: "dune.run.5k.weekly.v1"
        }
    }
}

struct CompetitionWeek: Codable, Hashable, Sendable {
    let start: Date
    let end: Date

    static func containing(_ date: Date) -> CompetitionWeek {
        // Foundation's reference date is Monday, 2001-01-01 00:00:00 UTC.
        let duration: TimeInterval = 7 * 86_400
        let index = floor(date.timeIntervalSinceReferenceDate / duration)
        let start = Date(timeIntervalSinceReferenceDate: index * duration)
        return CompetitionWeek(start: start, end: start.addingTimeInterval(duration))
    }
}

/// A prerelease occurrence with the regular week's scoring boundary and a later server start.
enum CompetitionTestSeason {
    static let serverStart = Date(timeIntervalSince1970: 1_797_861_600) // 2026-12-21 14:00 UTC
    static let week = CompetitionWeek.containing(serverStart)
    static let challengeLeaderboardID = "dune.test.activity.weekly.challenge.score.v1"
    static let challengeDefinitionID = "dune.test.activity.weekly.challenge.v1"

    static func leaderboardID(for event: CompetitionEvent) -> String {
        switch event {
        case .weeklyActivity: "dune.test.activity.weekly.v1"
        case .fiveK: "dune.test.run.5k.weekly.v1"
        }
    }

    static func usesTestBoards(at date: Date, verifiedTestInstall: Bool) -> Bool {
        verifiedTestInstall && date >= week.start && date < week.end
    }

    static func weekForOccurrence(start: Date, duration: TimeInterval, nextStart: Date?, challenge: Bool) -> CompetitionWeek? {
        let expectedNext = challenge ? week.end : serverStart.addingTimeInterval(7 * 86_400)
        guard start == serverStart, duration == week.end.timeIntervalSince(serverStart),
              nextStart == nil || nextStart == expectedNext else { return nil }
        return week
    }
}

struct CompetitionDay: Codable, Hashable, Sendable {
    let date: Date
    let points: Int?
    let activeMinutes: Int?
}

struct CompetitionScores: Codable, Hashable, Sendable {
    let week: CompetitionWeek
    let days: [CompetitionDay]
    let activityPoints: Int?
    let fiveKSeconds: Int?
    let updatedAt: Date

    func score(for event: CompetitionEvent) -> Int? {
        switch event {
        case .weeklyActivity: activityPoints
        case .fiveK: fiveKSeconds
        }
    }
}

protocol CompetitionEvidenceFetching: Sendable {
    func fetchScores(week: CompetitionWeek, now: Date) async throws -> CompetitionScores
    func fetchScores(week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>) async throws -> CompetitionScores
}

extension CompetitionEvidenceFetching {
    func fetchScores(week: CompetitionWeek, now: Date, events: Set<CompetitionEvent>) async throws -> CompetitionScores {
        try await fetchScores(week: week, now: now)
    }
}
