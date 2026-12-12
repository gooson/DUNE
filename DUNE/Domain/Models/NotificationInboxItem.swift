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
    }

    let destination: Destination
    let workoutID: String?
    let badgeAwards: [WorkoutBadgeAward]?

    init(destination: Destination, workoutID: String?, badgeAwards: [WorkoutBadgeAward]? = nil) {
        self.destination = destination
        self.workoutID = workoutID
        self.badgeAwards = badgeAwards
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
