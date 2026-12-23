import Foundation
import Testing
import UserNotifications
@testable import DUNE

@Suite("PostureReminderScheduler")
@MainActor
struct PostureReminderSchedulerTests {
    @Test("Posture copy is stable for a retry and changes with the next assessment week")
    func weeklyCopy() throws {
        let now = Date.now
        let next = try #require(Calendar.current.date(byAdding: .day, value: 7, to: now))
        let first = PostureReminderScheduler.reminderCopy(on: now)
        #expect(first.title == PostureReminderScheduler.reminderCopy(on: now).title)
        #expect(first.title != PostureReminderScheduler.reminderCopy(on: next).title)
    }

    @Test("Scheduled posture reminder carries an assessment destination")
    func scheduledPayload() async throws {
        let suiteName = "PostureReminderSchedulerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: PostureReminderScheduler.settingsKey)
        let scheduler = RecordingReminderNotificationScheduler()

        await PostureReminderScheduler(
            notificationScheduler: scheduler,
            userDefaults: defaults
        ).refreshSchedule()

        let request = try #require(scheduler.requests.first)
        let payload = NotificationResponsePayload(userInfo: request.content.userInfo)
        #expect(payload.routeKind == NotificationRoute.postureAssessment.destination.rawValue)
        #expect(payload.insightType == HealthInsight.InsightType.postureReminder.rawValue)
    }
}

@Suite("DailyDigestScheduler")
@MainActor
struct DailyDigestSchedulerTests {
    @Test("Scheduled daily digest opens its summary")
    func scheduledPayload() async throws {
        let suiteName = "DailyDigestSchedulerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(true, forKey: DailyDigestScheduler.settingsKey)
        let scheduler = RecordingReminderNotificationScheduler()

        await DailyDigestScheduler(
            notificationScheduler: scheduler,
            userDefaults: defaults,
            facts: { _ in nil }, availableSlots: { 7 }
        ).refreshSchedule()

        let request = try #require(scheduler.requests.first)
        let payload = NotificationResponsePayload(userInfo: request.content.userInfo)
        #expect(payload.routeKind == NotificationRoute.dailyDigest.destination.rawValue)
        #expect(payload.insightType == HealthInsight.InsightType.dailyDigest.rawValue)
        #expect(scheduler.requests.count == 7)
        #expect(Set(scheduler.requests.map(\.content.title)).count == 7)
    }

    @Test("Snapshot is only scheduled for today with time-independent future fallbacks")
    func datedSnapshot() async throws {
        let suiteName = "DailyDigestSchedulerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let date = try #require(calendar.date(from: .init(year: 2026, month: 12, day: 23, hour: 19)))
        defaults.set(true, forKey: DailyDigestScheduler.showsValuesKey)
        let scheduler = RecordingReminderNotificationScheduler()
        let digest = DailyDigestScheduler(notificationScheduler: scheduler, userDefaults: defaults, calendar: calendar,
            now: { date }, facts: { _ in nil }, availableSlots: { 11 })
        let requests = digest.makeRequests(now: date, facts: .init(date: date, steps: 12_430), slots: 11)
        #expect(requests.count == 11)
        let dated = requests.filter { NotificationPreviewMetric.decode($0.content.userInfo) != nil }
        #expect(dated.count == 1)
        #expect((dated.first?.trigger as? UNCalendarNotificationTrigger)?.repeats == false)
        #expect(requests.filter { ($0.trigger as? UNCalendarNotificationTrigger)?.repeats == true }.count == 6)
        let constrained = digest.makeRequests(now: date, facts: .init(date: date, steps: 12_430), slots: 1)
        #expect(constrained.count == 1)
        #expect((constrained.first?.trigger as? UNCalendarNotificationTrigger)?.repeats == true)
        #expect(constrained.first.flatMap { NotificationPreviewMetric.decode($0.content.userInfo) } == nil)
        defaults.set(false, forKey: DailyDigestScheduler.showsValuesKey)
        let privateRequests = digest.makeRequests(now: date, facts: .init(date: date, steps: 12_430), slots: 11)
        #expect(privateRequests.count == 7)
        #expect(privateRequests.allSatisfy { NotificationPreviewMetric.decode($0.content.userInfo) == nil })
        #expect(privateRequests.allSatisfy { !$0.content.body.contains(12_430.formatted()) })
    }
}

@MainActor
private final class RecordingReminderNotificationScheduler: BedtimeReminderNotificationScheduling {
    var requests: [UNNotificationRequest] = []

    func isAuthorized() async -> Bool { true }

    func add(_ request: UNNotificationRequest) async throws {
        requests.append(request)
    }

    func pendingReminder(identifier: String) async -> UNNotificationRequest? { nil }

    func removePendingReminder(identifier: String) { }
}
