import Foundation

/// Represents a meaningful health insight that can trigger a local notification.
struct HealthInsight: Sendable {

    /// The type of health insight detected.
    enum InsightType: String, Sendable, CaseIterable, Codable {
        case hrvAnomaly
        case rhrAnomaly
        case sleepComplete
        case sleepDebt
        case stepGoal
        case waterGoal
        case weightUpdate
        case bodyFatUpdate
        case bmiUpdate
        case workoutPR
        case lifeChecklistReminder
        case postureReminder
        case dailyDigest
        case healthTrend
    }

    /// Severity of the insight (determines notification priority).
    enum Severity: Sendable {
        case informational   // Sleep complete, weight update, etc.
        case attention        // HRV/RHR anomaly
        case celebration      // PR achieved, step goal hit
    }

    let type: InsightType
    let title: String
    let body: String
    let severity: Severity
    let date: Date
    let route: NotificationRoute?
    let celebration: CelebrationSnapshot?
    let previewMetric: NotificationPreviewMetric?

    init(
        type: InsightType,
        title: String,
        body: String,
        severity: Severity,
        date: Date = Date(),
        route: NotificationRoute? = nil,
        celebration: CelebrationSnapshot? = nil,
        previewMetric: NotificationPreviewMetric? = nil
    ) {
        self.type = type
        self.title = title
        self.body = body
        self.severity = severity
        self.date = date
        self.route = route
        self.celebration = celebration
        self.previewMetric = previewMetric?.isValid == true ? previewMetric : nil
    }
}
