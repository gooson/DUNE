import Foundation
import UserNotifications

/// Keeps notification navigation separate from workout lifecycle navigation.
final class WatchPlanNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = WatchPlanNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        guard !SiriDiagnosticNotification.owns(response.notification.request.identifier) else {
            completionHandler()
            return
        }
        let action = response.actionIdentifier
        if (action == UNNotificationDefaultActionIdentifier || action == CelebrationSnapshot.openActionIdentifier),
           let snapshot = WatchCelebrationCategory.snapshot(from: response.notification.request.content) {
            Task { @MainActor in WatchCelebrationNavigation.shared.enqueue(snapshot) }
        } else if action == UNNotificationDefaultActionIdentifier,
           let raw = response.notification.request.content.userInfo["workoutPlanAdjustmentID"] as? String,
           let id = UUID(uuidString: raw) {
            Task { @MainActor in WatchConnectivityManager.shared.handleWorkoutAdjustmentNotification(id: id) }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if SiriDiagnosticNotification.owns(notification.request.identifier) {
            completionHandler(SiriDiagnosticNotification.presentation(for: notification.request.content))
            return
        }
        completionHandler(Self.foregroundOptions(for: notification.request.content))
    }

    static func foregroundOptions(for content: UNNotificationContent) -> UNNotificationPresentationOptions {
        // The user controls whether to open the alert; routing itself waits until the workout is idle.
        if content.userInfo["workoutPlanAdjustmentID"] != nil || WatchCelebrationCategory.snapshot(from: content) != nil {
            return [.banner, .sound]
        }
        return []
    }
}
