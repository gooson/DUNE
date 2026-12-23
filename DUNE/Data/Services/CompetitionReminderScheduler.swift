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

    static func makeRequests(now: Date = .now) -> [UNNotificationRequest] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = CompetitionWeek.timeZone
        return [(mondayID, 2, 0), (sundayID, 1, 12)].map { identifier, weekday, hour in
            var components = DateComponents()
            components.calendar = calendar
            components.timeZone = CompetitionWeek.timeZone
            components.weekday = weekday
            components.hour = hour
            components.minute = 0
            let date = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) ?? now
            let (title, body) = identifier == mondayID
                ? AdaptiveNotificationCopy.choose(
                    (String(localized: "🏁 A new round begins"), String(localized: "This week's workout league is open.")),
                    alternatives: [
                        (String(localized: "🏁 A fresh week in the league"), String(localized: "See which workouts count in this round."))
                    ],
                    on: date, cadence: .week, calendar: calendar
                )
                : AdaptiveNotificationCopy.choose(
                    (String(localized: "🏁 The final day of the round"), String(localized: "Check the standings before the workout league closes.")),
                    alternatives: [
                        (String(localized: "The workout league closes soon"), String(localized: "Check your progress before this week's round ends."))
                    ],
                    on: date, cadence: .week, calendar: calendar
                )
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
