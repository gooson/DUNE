import Foundation

/// The paired phone supplies only the confirmed weekly score and rank.
struct WatchCompetitionSnapshot: Codable, Hashable, Sendable {
    static let contextKey = "competitionSnapshot.v1"

    struct Record: Codable, Hashable, Sendable {
        let score: Int
        let rank: Int
        let updatedAt: Date
        let weekEnd: Date

        var isValid: Bool {
            (0...700).contains(score) && rank > 0
                && updatedAt.timeIntervalSinceReferenceDate.isFinite
                && weekEnd.timeIntervalSinceReferenceDate.isFinite
                && updatedAt < weekEnd && weekEnd.timeIntervalSince(updatedAt) <= 7 * 86_400
        }
    }

    let generatedAt: Date
    let record: Record?

    func isCurrent(at date: Date) -> Bool {
        guard let record, record.isValid else { return false }
        return record.updatedAt <= date && date < record.weekEnd
    }

    func isFresh(at date: Date) -> Bool {
        guard isCurrent(at: date), let record else { return false }
        return date.timeIntervalSince(record.updatedAt) <= 86_400
    }

    func canRestore(after withdrawal: Date?) -> Bool {
        guard record != nil, let withdrawal else { return true }
        return generatedAt > withdrawal
    }

    /// A nil record is an explicit removal, including when participation is withdrawn.
    func shouldReplace(_ previous: Self?) -> Bool {
        guard generatedAt.timeIntervalSinceReferenceDate.isFinite,
              record?.isValid != false,
              record.map({ $0.updatedAt <= generatedAt }) != false else { return false }
        guard let previous else { return true }
        if generatedAt == previous.generatedAt {
            return record == nil || previous.record != nil
        }
        return generatedAt > previous.generatedAt
    }
}
