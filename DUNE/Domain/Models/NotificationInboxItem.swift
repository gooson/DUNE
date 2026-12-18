import Foundation

/// In-app navigation metadata attached to an alert item.
struct NotificationRoute: Codable, Sendable, Hashable {
    enum Destination: String, Codable, Sendable {
        case workoutDetail
        case activityPersonalRecords
        case notificationHub
        case sleepDetail
        case postureAssessment
        case dailyDigest
        case lifeChecklist
        case healthTrend
    }

    let destination: Destination
    let workoutID: String?
    let badgeAwards: [WorkoutBadgeAward]?
    let trendMetric: HealthTrendMetric?
    let trendReferenceDate: Date?

    private enum CodingKeys: String, CodingKey {
        case destination, workoutID, badgeAwards, trendMetric, trendReferenceDate
    }

    init(destination: Destination, workoutID: String?, badgeAwards: [WorkoutBadgeAward]? = nil, trendMetric: HealthTrendMetric? = nil, trendReferenceDate: Date? = nil) {
        self.trendMetric = trendMetric
        self.trendReferenceDate = trendReferenceDate
        self.destination = destination
        self.workoutID = workoutID
        let validAwards = badgeAwards?.filter(\.hasValidDisplayValue)
        self.badgeAwards = validAwards?.isEmpty == false ? validAwards : nil
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let destination = try values.decode(Destination.self, forKey: .destination)
        let workoutID = try values.decodeIfPresent(String.self, forKey: .workoutID)
        // A malformed or newer award must not discard the route or unrelated inbox items.
        let awards = try? values.decodeIfPresent([WorkoutBadgeAward].self, forKey: .badgeAwards)
        self.init(destination: destination, workoutID: workoutID, badgeAwards: awards,
                  trendMetric: try? values.decodeIfPresent(HealthTrendMetric.self, forKey: .trendMetric),
                  trendReferenceDate: try? values.decodeIfPresent(Date.self, forKey: .trendReferenceDate))
    }

    static func workoutDetail(workoutID: String) -> NotificationRoute? {
        guard !workoutID.isEmpty else { return nil }
        return NotificationRoute(destination: .workoutDetail, workoutID: workoutID)
    }

    static let activityPersonalRecords = NotificationRoute(
        destination: .activityPersonalRecords,
        workoutID: nil
    )

    static let notificationHub = NotificationRoute(destination: .notificationHub, workoutID: nil)
    static let sleepDetail = NotificationRoute(destination: .sleepDetail, workoutID: nil)
    static let postureAssessment = NotificationRoute(destination: .postureAssessment, workoutID: nil)
    static let dailyDigest = NotificationRoute(destination: .dailyDigest, workoutID: nil)
    static func healthTrend(metric: HealthTrendMetric, referenceDate: Date) -> NotificationRoute {
        NotificationRoute(destination: .healthTrend, workoutID: nil, trendMetric: metric, trendReferenceDate: referenceDate)
    }

    static let lifeChecklist = NotificationRoute(destination: .lifeChecklist, workoutID: nil)
}

/// Persisted alert item shown in NotificationHubView.
struct NotificationInboxItem: Identifiable, Codable, Sendable, Equatable {
    enum Source: String, Codable, Sendable {
        case localNotification
    }

    let id: String
    let insightType: HealthInsight.InsightType
    let title: String
    let body: String
    let createdAt: Date
    var isRead: Bool
    var openedAt: Date?
    let route: NotificationRoute?
    let source: Source
}
