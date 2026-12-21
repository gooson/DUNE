import Foundation
import UserNotifications

/// Owns the two recurring league reminders. All writes are serialized so a stale
/// authorization result or an in-flight add cannot restore a cancelled request.
@MainActor
final class CompetitionReminderScheduler: CompetitionReminderScheduling {
    static let shared = CompetitionReminderScheduler()
    static let mondayID = "com.raftel.dune.competition.monday"
    static let sundayID = "com.raftel.dune.competition.sunday"

    private let center: UNUserNotificationCenter
    private var revision = UUID()
    private var tail: Task<Void, Never>?

    init(center: UNUserNotificationCenter = .current()) { self.center = center }

    func authorization() async -> CompetitionReminderAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .authorized
        case .denied: .denied
        default: .undetermined
        }
    }

    func requestAuthorization() async -> CompetitionReminderAuthorization {
        if await authorization() == .undetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                AppLogger.notification.error("[CompetitionReminder] Authorization failed: \(error.localizedDescription)")
            }
        }
        return await authorization()
    }

    func schedule() async {
        let token = UUID()
        revision = token
        let previous = tail
        let operation = Task { [self] in
            await previous?.value
            guard revision == token else { return }
            center.removePendingNotificationRequests(withIdentifiers: [Self.mondayID, Self.sundayID])
            for request in Self.makeRequests() {
                guard revision == token else { return }
                do {
                    try await center.add(request)
                } catch {
                    AppLogger.notification.error("[CompetitionReminder] Schedule failed: \(error.localizedDescription)")
                    continue
                }
                if revision != token {
                    center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                    return
                }
            }
        }
        tail = operation
        await operation.value
    }

    func cancel() {
        revision = UUID()
        center.removePendingNotificationRequests(withIdentifiers: [Self.mondayID, Self.sundayID])
    }

    static func makeRequests() -> [UNNotificationRequest] {
        let reminders: [(String, Int, Int, String, String)] = [
            (mondayID, 2, 0, String(localized: "A new workout league week is here"),
             String(localized: "See last week's results and start the new round.")),
            (sundayID, 1, 12, String(localized: "The workout league closes soon"),
             String(localized: "Check your progress before this week's round ends."))
        ]
        return reminders.map { identifier, weekday, hour, title, body in
            var components = DateComponents()
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = CompetitionWeek.timeZone
            components.calendar = calendar
            components.timeZone = CompetitionWeek.timeZone
            components.weekday = weekday
            components.hour = hour
            components.minute = 0
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = NotificationResponsePayload(
                routeKind: NotificationRoute.competition.destination.rawValue
            ).userInfo
            return UNNotificationRequest(
                identifier: identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            )
        }
    }
}
