#if !os(visionOS)
import Foundation
import UserNotifications

enum CheckInNotificationStatus: Equatable {
    case unknown, off, denied, notAuthorized, unavailable
    case scheduled(Date)
}

@MainActor
protocol CheckInNotificationScheduling: AnyObject {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func pendingRequests() async -> [UNNotificationRequest]
    func add(_ request: UNNotificationRequest) async throws
    func remove(identifier: String)
}

@MainActor
final class SystemCheckInNotifications: CheckInNotificationScheduling {
    private let center = UNUserNotificationCenter.current()

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func pendingRequests() async -> [UNNotificationRequest] {
        await center.pendingNotificationRequests()
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func remove(identifier: String) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

@MainActor
final class CheckInNotificationScheduler {
    static let identifier = "com.raftel.dune.check-in"
    private let notifications: any CheckInNotificationScheduling

    init(notifications: any CheckInNotificationScheduling) {
        self.notifications = notifications
    }

    func authorizationDenied() async -> Bool {
        await notifications.authorizationStatus() == .denied
    }

    func cancel() async -> CheckInNotificationStatus {
        notifications.remove(identifier: Self.identifier)
        return await pending() == nil ? .off : .unavailable
    }

    func refresh(_ schedule: CheckInSchedule, requestPermission: Bool) async -> CheckInNotificationStatus {
        guard schedule.enabled else { return await cancel() }

        var authorization = await notifications.authorizationStatus()
        if authorization == .notDetermined, requestPermission {
            _ = try? await notifications.requestAuthorization()
            authorization = await notifications.authorizationStatus()
        }
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else {
            notifications.remove(identifier: Self.identifier)
            return authorization == .denied ? .denied : .notAuthorized
        }

        if let next = verifiedDate(in: await pending(), matching: schedule) {
            return .scheduled(next)
        }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Today's Check-in")
        content.body = String(localized: "Review your workouts and habits for today.")
        content.sound = .default
        content.userInfo = NotificationResponsePayload(routeKind: NotificationRoute.checkIn.destination.rawValue).userInfo

        let trigger = UNCalendarNotificationTrigger(dateMatching: schedule.matchingComponents, repeats: true)
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
        do {
            try await notifications.add(request)
        } catch {
            notifications.remove(identifier: Self.identifier)
            return .unavailable
        }

        guard let next = verifiedDate(in: await pending(), matching: schedule) else {
            notifications.remove(identifier: Self.identifier)
            return .unavailable
        }
        return .scheduled(next)
    }

    private func pending() async -> UNNotificationRequest? {
        await notifications.pendingRequests().first { $0.identifier == Self.identifier }
    }

    private func verifiedDate(in request: UNNotificationRequest?, matching schedule: CheckInSchedule) -> Date? {
        guard let request, let trigger = request.trigger as? UNCalendarNotificationTrigger, trigger.repeats,
              trigger.dateComponents.hour == schedule.hour,
              trigger.dateComponents.minute == schedule.minute,
              trigger.dateComponents.weekday == schedule.matchingComponents.weekday,
              NotificationResponsePayload(userInfo: request.content.userInfo).routeKind
                == NotificationRoute.checkIn.destination.rawValue else { return nil }
        return trigger.nextTriggerDate()
    }
}

#if DEBUG
@MainActor
final class CheckInTestNotificationCenter: CheckInNotificationScheduling {
    var authorization: UNAuthorizationStatus
    var requests: [UNNotificationRequest] = []
    var failsToAdd = false
    var discardAddedRequest = false

    init(authorization: UNAuthorizationStatus = .authorized) {
        self.authorization = authorization
    }

    func authorizationStatus() async -> UNAuthorizationStatus { authorization }
    func requestAuthorization() async throws -> Bool { authorization == .authorized }
    func pendingRequests() async -> [UNNotificationRequest] { requests }

    func add(_ request: UNNotificationRequest) async throws {
        if failsToAdd { throw CheckInStorageError.unavailable }
        remove(identifier: request.identifier)
        if !discardAddedRequest { requests.append(request) }
    }

    func remove(identifier: String) {
        requests.removeAll { $0.identifier == identifier }
    }
}
#endif
#endif
