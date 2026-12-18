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
            content.title = String(localized: "Your trend has changed")
            content.body = String(localized: "Open DUNE to review your recent 5 days.")
        }
        content.sound = .default
        content.categoryIdentifier = insight.type.rawValue
        content.badge = NSNumber(value: inboxManager.unreadCount())
        content.userInfo = inboxManager.notificationUserInfo(for: inboxItem)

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
            if insight.celebration != nil, await isAuthorized() {
                // Both attempts share the same request and inbox item.
                do {
                    try await submitRequest(request)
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
