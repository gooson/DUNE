import Foundation

/// Small, versioned phone-owned event snapshot. No raw workout samples are transferred.
struct WatchSeasonalMissionSnapshot: Codable, Hashable, Sendable {
    static let contextKey = "seasonalMissionSnapshot.v1"

    enum Status: String, Codable, Hashable, Sendable {
        case upcoming, active, checking, earned, ended
    }

    struct Event: Codable, Hashable, Sendable {
        let id: String
        let title: String
        let requirement: String
        let start: Date
        let end: Date
        let status: Status
        let currentValue: Double?
        let targetValue: Double?
        let unit: String?
        let suggestedActivityRawValue: String?
        let canStartWorkout: Bool
        let artworkData: Data?

        var progress: Double? {
            guard let currentValue, let targetValue,
                  currentValue.isFinite, targetValue.isFinite, targetValue > 0 else { return nil }
            return max(0, min(1, currentValue / targetValue))
        }

        var hasValidDates: Bool { start < end }
    }

    let generatedAt: Date
    let event: Event?

    func isFresh(at date: Date = Date()) -> Bool {
        generatedAt <= date && date.timeIntervalSince(generatedAt) <= 24 * 60 * 60
    }

    /// An actionable, current workout mission gets priority on the Watch home.
    func canStartWorkout(at date: Date = Date()) -> Bool {
        guard let event, isFresh(at: date), event.canStartWorkout,
              date >= event.start, date < event.end else { return false }
        return event.status != .earned && event.status != .ended
    }

    func shouldReplace(_ previous: WatchSeasonalMissionSnapshot?) -> Bool {
        guard generatedAt.timeIntervalSinceReferenceDate.isFinite,
              event?.hasValidDates != false,
              (event?.artworkData?.count ?? 0) <= 48_000 else { return false }
        return previous.map { generatedAt >= $0.generatedAt } ?? true
    }
}
