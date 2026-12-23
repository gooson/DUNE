import Foundation
import UserNotifications

/// Receives local notification interactions and forwards them into app routing.
///
/// Both delegate methods use the completion-handler signature (not the async
/// overload) so that the completion handler is always called on the main thread.
/// The async overload resumes on an arbitrary executor after `await`, which
/// causes UIKit's internal `_performBlockAfterCATransactionCommitSynchronizes:`
/// to assert when the completion fires off-main.
final class AppNotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let foregroundPresentationOptions: UNNotificationPresentationOptions = [
        .banner,
        .list,
        .sound,
        .badge
    ]

    private let responseHandler: @Sendable (NotificationResponsePayload) -> Void
    private let inbox: NotificationInboxManager

    init(
        inbox: NotificationInboxManager = .shared,
        responseHandler: (@Sendable (NotificationResponsePayload) -> Void)? = nil
    ) {
        self.inbox = inbox
        self.responseHandler = responseHandler ?? { @Sendable payload in
            inbox.handleNotificationResponse(
                userInfo: payload.userInfo,
                fallbackTitle: payload.title,
                fallbackBody: payload.body,
                fallbackDate: payload.date ?? Date()
            )
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if SiriDiagnosticNotification.owns(notification.request.identifier) {
            completionHandler(SiriDiagnosticNotification.presentation(for: notification.request.content))
            return
        }
        if DailyDigestScheduler.owns(notification.request.identifier) {
            _ = inbox.payloadForDelivery(notification)
        }
        completionHandler(Self.foregroundPresentationOptions)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        guard !SiriDiagnosticNotification.owns(response.notification.request.identifier) else {
            completionHandler()
            return
        }
        let payload = inbox.payloadForDelivery(response.notification)
        AppLogger.notification.info("[NotificationDelegate] didReceive: itemID=\(payload.itemID ?? "nil"), routeKind=\(payload.routeKind ?? "nil"), insightType=\(payload.insightType ?? "nil")")
        // UNUserNotificationCenter calls delegate methods on the main thread,
        // so responseHandler and completionHandler can be invoked synchronously.
        responseHandler(payload)
        completionHandler()
    }
}
