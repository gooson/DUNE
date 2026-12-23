import Foundation
import UserNotifications

/// Wraps UNUserNotificationCenter for local notification delivery.
final class NotificationServiceImpl: NotificationService, @unchecked Sendable {

    private let center = UNUserNotificationCenter.current()
    private let inboxManager: NotificationInboxManager
    private let authorizationCheck: (@Sendable () async -> Bool)?
    private let submit: (@Sendable (UNNotificationRequest) async throws -> Void)?
    private let trendSettings: HealthTrendSettingsStore

    init(inboxManager: NotificationInboxManager = .shared, trendSettings: HealthTrendSettingsStore = .shared,
         authorizationCheck: (@Sendable () async -> Bool)? = nil,
         submit: (@Sendable (UNNotificationRequest) async throws -> Void)? = nil) {
        self.authorizationCheck = authorizationCheck
        self.submit = submit
        self.trendSettings = trendSettings
        self.inboxManager = inboxManager
    }

    func requestAuthorization() async throws -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            AppLogger.notification.error("[NotificationService] Authorization request failed: \(error.localizedDescription)")
            throw error
        }
    }

    func isAuthorized() async -> Bool {
        if let authorizationCheck { return await authorizationCheck() }
        let settings = await center.notificationSettings()
        return Self.isDeliveryAuthorized(settings.authorizationStatus)
    }

    static func isDeliveryAuthorized(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined, .denied: return false
        @unknown default: return false
        }
    }

    func send(_ insight: HealthInsight) async {
        _ = await send(insight, identifier: nil)
    }

    func send(_ insight: HealthInsight, replacingIdentifier: String) async {
        _ = await send(insight, identifier: replacingIdentifier)
    }

    func sendDailyGoal(_ insight: HealthInsight) async -> Bool {
        guard insight.type == .stepGoal || insight.type == .waterGoal,
              insight.celebration?.encoded() != nil else { return false }
        return await send(insight, identifier: nil, removeFailedInboxItem: true)
    }

    private func send(_ insight: HealthInsight, identifier: String?, removeFailedInboxItem: Bool = false) async -> Bool {
        // Trend opt-in controls inbox creation independently of system permission.
        let isTrend = insight.type == .healthTrend
        let authorized = await isAuthorized()
        guard isTrend || authorized else { return false }
        let inboxItem = inboxManager.recordSentInsight(insight)
        guard authorized else { return false }

        let content = UNMutableNotificationContent()
        content.title = insight.title
        content.body = insight.body
        if isTrend && !trendSettings.showsValuesOnLockScreen {
            content.title = AdaptiveNotificationCopy.choose(String(localized: "Your trend has changed"),
                alternatives: [String(localized: "A change in your recent records"), String(localized: "Your recent health trends")], on: insight.date)
            content.body = String(localized: "Open DUNE to review your recent 5 days.")
        }
        content.sound = .default
        content.categoryIdentifier = insight.type.rawValue
        content.badge = NSNumber(value: inboxManager.unreadCount())
        content.userInfo = inboxManager.notificationUserInfo(for: inboxItem)

#if os(iOS)
        let media: NotificationPreviewAttachment?
        if !isTrend, let preview = NotificationPreviewContent.resolve(for: inboxItem) {
            media = await NotificationPreviewAttachment.make(for: preview)
        } else {
            media = nil
        }
        if let media { content.attachments = [media.attachment] }
        defer { media?.cleanup() }
#endif
        let request = UNNotificationRequest(
            identifier: identifier ?? inboxItem.id,
            content: content,
            trigger: nil  // Deliver immediately
        )

        var accepted = false
        do {
            try await submitRequest(request)
            accepted = true
            AppLogger.notification.info("[NotificationService] Sent: \(insight.type.rawValue, privacy: .public) — \(insight.title, privacy: .private)")
        } catch {
            AppLogger.notification.error("[NotificationService] Send failed: \(error.localizedDescription)")
            if (insight.celebration != nil || !content.attachments.isEmpty), await isAuthorized() {
                // Retry the same identifier and inbox item, without an invalid attachment.
                content.attachments = []
                let fallback = UNNotificationRequest(identifier: request.identifier, content: content, trigger: nil)
                do {
                    try await submitRequest(fallback)
                    accepted = true
                    AppLogger.notification.info("[NotificationService] Celebration submission recovered")
                } catch {
                    AppLogger.notification.error("[NotificationService] Celebration retry failed: \(error.localizedDescription, privacy: .private)")
                }
            }
        }
        if !accepted, removeFailedInboxItem {
            _ = inboxManager.delete(id: inboxItem.id)
        }
        return accepted
    }

    private func submitRequest(_ request: UNNotificationRequest) async throws {
        if let submit { try await submit(request) }
        else { try await center.add(request) }
    }
}
