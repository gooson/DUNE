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
