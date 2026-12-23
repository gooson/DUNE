import Foundation

enum CompetitionEvent: String, CaseIterable, Codable, Hashable, Sendable {
    case weeklyActivity, fiveK, ironTotal

    var leaderboardID: String {
        switch self {
        case .weeklyActivity: "dune.activity.weekly.v1"
        case .fiveK: "dune.run.5k.weekly.v1"
        case .ironTotal: "dune.strength.total.weekly.v1"
        }
    }

    var maximumScore: Int {
        switch self {
        case .weeklyActivity: 700
        case .fiveK: 7 * 86_400
        case .ironTotal: 50_000_000
        }
    }
}

struct CompetitionWeek: Codable, Hashable, Sendable {
    let start: Date
    let end: Date

    /// GameKit's current occurrence is identified by its scoring interval. Its next
    /// start date belongs to a different occurrence and can be changed independently.
    func matchesOccurrence(start reportedStart: Date, duration: TimeInterval) -> Bool {
        guard duration.isFinite, duration > 0 else { return false }
        let reportedEnd = reportedStart.addingTimeInterval(duration)
        if abs(reportedStart.timeIntervalSince(start)) < 1,
           abs(reportedEnd.timeIntervalSince(end)) < 1 { return true }

        // The already-started preseason instance can retain the schedule it had
        // before App Store Connect was updated. Its dedicated leaderboard is safe
        // to use if the server accepts scores throughout our entire logical round.
        // DUNE still clips evidence and submissions to its own preseason dates.
        return self == CompetitionPreseason.week && duration <= Self.duration
            && reportedStart <= start && reportedEnd >= end
    }

    static let timeZone = TimeZone(secondsFromGMT: 9 * 3600) ?? .gmt
    static let regularStart = Date(timeIntervalSince1970: 1_798_383_600) // 2026-12-28 00:00 KST
    static let duration: TimeInterval = 7 * 86_400

    static func containing(_ date: Date) -> CompetitionWeek {
        if date >= CompetitionPreseason.week.start, date < regularStart {
            return CompetitionPreseason.week
        }
        let index = floor(date.timeIntervalSince(regularStart) / duration)
        let start = regularStart.addingTimeInterval(index * duration)
        return CompetitionWeek(start: start, end: start.addingTimeInterval(duration))
    }

    // The shortened preseason begins mid-day; all subsequent scoring days start at KST midnight.
    var scoringDays: [DateInterval] {
        var days: [DateInterval] = []
        var cursor = start
        while cursor < end {
            let index = floor(cursor.timeIntervalSince(Self.regularStart) / 86_400)
            let nextMidnight = Self.regularStart.addingTimeInterval((index + 1) * 86_400)
            let next = min(nextMidnight, end)
            days.append(DateInterval(start: cursor, end: next))
            cursor = next
        }
        return days
    }
}

/// The same opening occurrence is used by every distribution channel.
enum CompetitionPreseason {
    static let week = CompetitionWeek(
        start: Date(timeIntervalSince1970: 1_797_876_060), // 2026-12-22 03:01 KST
        end: CompetitionWeek.regularStart
    )
    static let challengeLeaderboardID = "dune.test.activity.weekly.challenge.score.v1"
    static let challengeDefinitionID = "dune.test.activity.weekly.challenge.v1"

    static func leaderboardID(for event: CompetitionEvent) -> String {
        switch event {
        case .weeklyActivity: "dune.test.activity.weekly.v1"
        case .fiveK: "dune.test.run.5k.weekly.v1"
        case .ironTotal: "dune.test.strength.total.weekly.v1"
        }
    }

}

struct CompetitionDay: Codable, Hashable, Sendable {
    let date: Date
    let points: Int?
    let activeMinutes: Int?
}

/// Private, on-device set evidence. Only the aggregated whole kilograms leave the device.
struct CompetitionStrengthScore: Codable, Hashable, Sendable {
    struct WeightedSet: Codable, Hashable, Sendable, Identifiable {
        let id: UUID
        let weightKg: Double
        let reps: Int

        var volumeKg: Double { weightKg * Double(reps) }
    }

    struct Contribution: Codable, Hashable, Sendable, Identifiable {
        let id: UUID
        let date: Date
        let exerciseName: String
        let sets: [WeightedSet]

        var volumeKg: Double { sets.reduce(0) { $0 + $1.volumeKg } }
    }

    let contributions: [Contribution]
    let kilograms: Int?

    var setCount: Int { contributions.reduce(0) { $0 + $1.sets.count } }
}

struct CompetitionScores: Codable, Hashable, Sendable {
    let week: CompetitionWeek
    let days: [CompetitionDay]
    let activityPoints: Int?
    let fiveKSeconds: Int?
    let updatedAt: Date
    /// nil means the local strength source was not requested or could not be read.
    var strength: CompetitionStrengthScore? = nil
    /// nil is the legacy complete preview; a set identifies successfully queried events.
    var previewedEvents: Set<CompetitionEvent>? = nil

    func canPreview(_ event: CompetitionEvent) -> Bool {
        (previewedEvents?.contains(event) ?? true) && (event != .ironTotal || strength != nil)
    }

    func score(for event: CompetitionEvent) -> Int? {
        switch event {
        case .weeklyActivity: activityPoints
        case .fiveK: fiveKSeconds
        case .ironTotal: strength?.kilograms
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
