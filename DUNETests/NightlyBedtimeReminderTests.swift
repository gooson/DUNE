import Foundation
import Testing
import UserNotifications
@testable import DUNE

@Suite("NightlyBedtimeReminder")
@MainActor
struct NightlyBedtimeReminderTests {
    private func fixture() -> (NightlyBedtimeReminder, MockNightlyScheduler, Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let now = calendar.date(from: DateComponents(year: 2030, month: 12, day: 13, hour: 12))!
        let scheduler = MockNightlyScheduler()
        return (NightlyBedtimeReminder(scheduler: scheduler, calendar: calendar, now: { now }), scheduler, now)
    }

    @Test("Permission is requested only by the explicit permission method")
    func explicitPermissionRequest() async throws {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .notDetermined

        #expect(await sut.status() == .permissionRequired)
        #expect(await sut.schedule(plan: .init()) == .permissionRequired)
        #expect(scheduler.requestAuthorizationCount == 0)

        scheduler.grantedOnRequest = true
        #expect(try await sut.requestPermission() == .authorized)
        #expect(scheduler.requestAuthorizationCount == 1)
    }

    @Test("Denied permission reports a distinct state and does not enqueue")
    func deniedPermission() async {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .denied

        #expect(await sut.permission() == .denied)
        #expect(await sut.status() == .permissionDenied)
        #expect(await sut.schedule(plan: .init()) == .permissionDenied)
        #expect(scheduler.addCount == 0)
    }

    @Test("One-off request has a distinct identifier and verified pending date")
    func schedulesAndReadsBack() async throws {
        let (sut, scheduler, now) = fixture()
        scheduler.authorization = .authorized
        let plan = NightlyBedtimePlan()

        let result = await sut.schedule(plan: plan)
        let planned = try #require(plan.schedule(now: now, calendar: scheduler.calendar))

        #expect(result == .scheduled(planned.reminder))
        #expect(await sut.status() == .pending(planned.reminder))
        #expect(scheduler.request?.identifier == NightlyBedtimeReminder.requestIdentifier)
        #expect(scheduler.request?.identifier != "com.raftel.dune.bedtime-reminder")
        let clock = planned.bedtime.formatted(Date.FormatStyle(date: .omitted, time: .shortened,
                                                             calendar: scheduler.calendar, timeZone: scheduler.calendar.timeZone))
        let duration = Duration.seconds(30 * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
        let saved = try #require(scheduler.request)
        #expect(saved.content.title.contains(clock))
        #expect(saved.content.body.contains(duration))

        let updated = NightlyBedtimePlan(sleepMinutes: 405, wakeMinutes: 405, leadMinutes: 0)
        let midnight = try #require(updated.schedule(now: now, calendar: scheduler.calendar))
        #expect(await sut.schedule(plan: updated) == .scheduled(midnight.bedtime))
        #expect(scheduler.request?.content.title != saved.content.title)
        #expect(scheduler.request?.content.body == String(localized: "It's the bedtime you chose."))

        sut.cancel()
        #expect(await sut.status() == .notScheduled)
    }

    @Test("Past preparation time clears a previous request and is not enqueued")
    func expiredReminder() async throws {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .authorized
        scheduler.request = UNNotificationRequest(identifier: NightlyBedtimeReminder.requestIdentifier,
                                                   content: UNMutableNotificationContent(), trigger: nil)
        let past = scheduler.calendar.date(from: DateComponents(year: 2030, month: 12, day: 13, hour: 23))!
        let late = NightlyBedtimeReminder(scheduler: scheduler, calendar: scheduler.calendar, now: { past })

        let result = await late.schedule(plan: .init())

        guard case .expired(let date) = result else {
            Issue.record("Expected expired reminder")
            return
        }
        #expect(date < past)
        #expect(scheduler.request == nil)
        #expect(scheduler.addCount == 0)
        _ = sut
    }

    @Test("Invalid values never enqueue a request")
    func invalidPlan() async {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .authorized

        #expect(await sut.schedule(plan: .init(sleepMinutes: 0)) == .invalidPlan)
        #expect(scheduler.addCount == 0)
    }

    @Test("A missing pending request after add is a scheduling failure")
    func missingReadback() async {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .authorized
        scheduler.dropAddedRequest = true

        let result = await sut.schedule(plan: .init())

        guard case .failed = result else {
            Issue.record("Expected failed readback")
            return
        }
    }

    @Test("Notification center errors are reported to the caller")
    func addFailure() async {
        let (sut, scheduler, _) = fixture()
        scheduler.authorization = .authorized
        scheduler.failAdd = true

        let result = await sut.schedule(plan: .init())

        guard case .failed = result else {
            Issue.record("Expected scheduling failure")
            return
        }
        #expect(scheduler.request == nil)
    }
}

@MainActor
private final class MockNightlyScheduler: NightlyBedtimeNotificationScheduling {
    var authorization: UNAuthorizationStatus = .notDetermined
    var grantedOnRequest = false
    var requestAuthorizationCount = 0
    var addCount = 0
    var dropAddedRequest = false
    var failAdd = false
    var request: UNNotificationRequest?
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return value
    }

    func authorizationStatus() async -> UNAuthorizationStatus { authorization }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCount += 1
        authorization = grantedOnRequest ? .authorized : .denied
        return grantedOnRequest
    }

    func add(_ request: UNNotificationRequest) async throws {
        addCount += 1
        if failAdd { throw MockError.addFailed }
        if !dropAddedRequest { self.request = request }
    }

    func pendingRequest(identifier: String) async -> UNNotificationRequest? {
        request?.identifier == identifier ? request : nil
    }

    func removePendingRequest(identifier: String) {
        if request?.identifier == identifier { request = nil }
    }
}

private enum MockError: Error {
    case addFailed
}
