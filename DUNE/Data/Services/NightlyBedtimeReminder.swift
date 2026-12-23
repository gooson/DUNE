import Foundation
import UserNotifications

@MainActor
protocol NightlyBedtimeNotificationScheduling {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func pendingRequest(identifier: String) async -> UNNotificationRequest?
    func removePendingRequest(identifier: String)
}

@MainActor
struct UserNotificationCenterNightlyBedtimeScheduler: NightlyBedtimeNotificationScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func pendingRequest(identifier: String) async -> UNNotificationRequest? {
        await center.pendingNotificationRequests().first { $0.identifier == identifier }
    }

    func removePendingRequest(identifier: String) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// Manages only the user's one-off plan reminder; the average-bedtime and Watch requests are separate.
@MainActor
final class NightlyBedtimeReminder {
    static let requestIdentifier = "com.raftel.dune.nightly-bedtime-plan"

    enum Permission: Equatable {
        case notDetermined
        case denied
        case authorized
    }

    enum Status: Equatable {
        case notScheduled
        case pending(Date)
        case permissionRequired
        case permissionDenied
    }

    enum ScheduleResult: Equatable {
        case scheduled(Date)
        case invalidPlan
        case expired(Date)
        case permissionRequired
        case permissionDenied
        case failed(String)
    }

    private let scheduler: NightlyBedtimeNotificationScheduling
    private let calendarOverride: Calendar?
    private let now: () -> Date

    init(
        scheduler: NightlyBedtimeNotificationScheduling = UserNotificationCenterNightlyBedtimeScheduler(),
        calendar: Calendar? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.scheduler = scheduler
        calendarOverride = calendar
        self.now = now
    }

    func permission() async -> Permission {
        switch await scheduler.authorizationStatus() {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }

    /// Call only in response to an explicit permission action in the UI.
    func requestPermission() async throws -> Permission {
        _ = try await scheduler.requestAuthorization()
        return await permission()
    }

    func status() async -> Status {
        switch await permission() {
        case .notDetermined: return .permissionRequired
        case .denied: return .permissionDenied
        case .authorized: break
        }

        guard let request = await scheduler.pendingRequest(identifier: Self.requestIdentifier),
              let date = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
              date > now() else {
            return .notScheduled
        }
        return .pending(date)
    }

    /// Replaces only this plan's pending reminder. A past reminder remains unscheduled.
    func schedule(plan: NightlyBedtimePlan) async -> ScheduleResult {
        let calendar = calendarOverride ?? .current
        guard let planSchedule = plan.schedule(now: now(), calendar: calendar) else {
            return .invalidPlan
        }

        guard planSchedule.reminder > now() else {
            scheduler.removePendingRequest(identifier: Self.requestIdentifier)
            return .expired(planSchedule.reminder)
        }

        switch await permission() {
        case .notDetermined: return .permissionRequired
        case .denied: return .permissionDenied
        case .authorized: break
        }

        // Express the computed instant unambiguously during a repeated local hour.
        var triggerCalendar = Calendar(identifier: .gregorian)
        triggerCalendar.timeZone = .gmt
        var components = triggerCalendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: planSchedule.reminder
        )
        components.calendar = triggerCalendar
        components.timeZone = triggerCalendar.timeZone

        let content = UNMutableNotificationContent()
        let bedtime = planSchedule.bedtime.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone)
        )
        content.title = AdaptiveNotificationCopy.choose(
            String(localized: "🌙 Bedtime at \(bedtime)"),
            alternatives: [String(localized: "🌙 Your sleep plan for \(bedtime)")],
            on: planSchedule.reminder, calendar: calendar
        )
        if plan.leadMinutes == 0 {
            content.body = String(localized: "It's the bedtime you chose.")
        } else {
            let lead = Duration.seconds(plan.leadMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
            content.body = AdaptiveNotificationCopy.choose(
                String(localized: "You planned \(lead) to wind down."),
                alternatives: [String(localized: "Your planned bedtime is \(lead) away.")],
                on: planSchedule.reminder, calendar: calendar
            )
        }
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: Self.requestIdentifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )

        scheduler.removePendingRequest(identifier: Self.requestIdentifier)
        do {
            try await scheduler.add(request)
            guard let saved = await scheduler.pendingRequest(identifier: Self.requestIdentifier),
                  let savedDate = (saved.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
                  savedDate > now(),
                  abs(savedDate.timeIntervalSince(planSchedule.reminder)) < 1 else {
                cancel()
                return .failed("The reminder could not be verified.")
            }
            return .scheduled(savedDate)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func cancel() {
        scheduler.removePendingRequest(identifier: Self.requestIdentifier)
    }
}
