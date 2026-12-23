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
    func remove(identifiers: [String])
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

    func remove(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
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

    private static let identifiers = [identifier] + (1...6).map { "\(identifier).next\($0)" }

    func cancel() async -> CheckInNotificationStatus {
        removeAll()
        return await notifications.pendingRequests().contains { Self.identifiers.contains($0.identifier) } ? .unavailable : .off
    }

    private func removeAll() {
        notifications.remove(identifiers: Self.identifiers)
    }

    func refresh(
        _ schedule: CheckInSchedule, requestPermission: Bool, recordedDay: Date? = nil
    ) async -> CheckInNotificationStatus {
        guard schedule.enabled else { return await cancel() }

        var authorization = await notifications.authorizationStatus()
        if authorization == .notDetermined, requestPermission {
            _ = try? await notifications.requestAuthorization()
            authorization = await notifications.authorizationStatus()
        }
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else {
            removeAll()
            return authorization == .denied ? .denied : .notAuthorized
        }

        await NotificationScheduleCapacityGate.shared.acquire()
        defer { NotificationScheduleCapacityGate.shared.release() }
        let pending = await notifications.pendingRequests()
        let existing = pending.filter { Self.identifiers.contains($0.identifier) }
        let remaining = 64 - (pending.count - existing.count)
        let requests = makeRequests(schedule, recordedDay: recordedDay, capacity: remaining)
        guard !requests.isEmpty else {
            removeAll()
            return .unavailable
        }
        let requestedIDs = Set(requests.map(\.identifier))
        let obsolete = existing.map(\.identifier).filter { !requestedIDs.contains($0) }
        if !obsolete.isEmpty { notifications.remove(identifiers: obsolete) }
        for request in requests {
            let saved = existing.first { $0.identifier == request.identifier }
            if let saved, matches(saved, request), saved.content.title == request.content.title,
               saved.content.body == request.content.body { continue }
            do {
                try await notifications.add(request)
            } catch {
                // An older wording is safe only if the trigger and route still match.
                if let saved, matches(saved, request) { continue }
                if request.identifier == Self.identifier {
                    removeAll()
                    return .unavailable
                }
                notifications.remove(identifiers: [request.identifier])
            }
        }
        guard let first = requests.first,
              let saved = await notifications.pendingRequests().first(where: { $0.identifier == Self.identifier }),
              matches(saved, first), let next = (saved.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() else {
            removeAll()
            return .unavailable
        }
        return .scheduled(next)
    }

    private func makeRequests(
        _ schedule: CheckInSchedule, recordedDay: Date?, capacity: Int
    ) -> [UNNotificationRequest] {
        let trigger = UNCalendarNotificationTrigger(dateMatching: schedule.matchingComponents, repeats: true)
        let calendar = Calendar.current
        guard capacity > 0, let next = trigger.nextTriggerDate() else { return [] }
        guard let recordedDay, calendar.isDate(next, inSameDayAs: recordedDay) else {
            return [request(schedule, on: next, trigger: trigger, identifier: Self.identifier)]
        }

        // A repeating trigger cannot skip just one occurrence. Bridge the next seven
        // occurrences until the next app refresh can restore the repeating request.
        var cursor = next
        var requests: [UNNotificationRequest] = []
        for id in Self.identifiers.prefix(capacity) {
            guard let date = schedule.expectedNextDate(after: cursor, calendar: calendar) else { break }
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let once = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            requests.append(request(schedule, on: date, trigger: once, identifier: id))
            cursor = date
        }
        return requests
    }

    private func request(
        _ schedule: CheckInSchedule, on date: Date, trigger: UNCalendarNotificationTrigger, identifier: String
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let (title, body) = schedule.repetition == .weekly
            ? AdaptiveNotificationCopy.choose(
                (String(localized: "📓 How was your week?"), String(localized: "Check in on today's plans.")),
                alternatives: [
                    (String(localized: "Your weekly check-in"), String(localized: "Take a moment to reflect on today's workouts and habits."))
                ],
                on: date, cadence: .week
            )
            : AdaptiveNotificationCopy.choose(
                (String(localized: "📝 How did your plans go?"), String(localized: "Look back on today's workouts and habits.")),
                alternatives: [
                    (String(localized: "Today's Check-in"), String(localized: "What would you like to remember about today?")),
                    (String(localized: "A moment for your day"), String(localized: "How did your workouts and habits fit into your plans?"))
                ],
                on: date
            )
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = NotificationResponsePayload(routeKind: NotificationRoute.checkIn.destination.rawValue).userInfo
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    private func matches(_ saved: UNNotificationRequest, _ request: UNNotificationRequest) -> Bool {
        guard let trigger = saved.trigger as? UNCalendarNotificationTrigger,
              let expected = request.trigger as? UNCalendarNotificationTrigger else { return false }
        return trigger.repeats == expected.repeats && trigger.dateComponents == expected.dateComponents
            && NotificationResponsePayload(userInfo: saved.content.userInfo).routeKind == NotificationRoute.checkIn.destination.rawValue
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
        remove(identifiers: [request.identifier])
        if !discardAddedRequest { requests.append(request) }
    }

    func remove(identifiers: [String]) {
        requests.removeAll { identifiers.contains($0.identifier) }
    }
}
#endif
#endif
