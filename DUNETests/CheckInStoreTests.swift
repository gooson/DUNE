import Foundation
import Testing
import UserNotifications
@testable import DUNE

@Suite("Check-in persistence and scheduling")
@MainActor
struct CheckInStoreTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func testFile() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "checkin.json")
    }

    @Test("Schedule and edited reflection survive reopening; skipping clears the answer")
    func persistence() throws {
        let url = testFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notifications = CheckInTestNotificationCenter()
        let store = CheckInStore(url: url, notifications: notifications)
        let now = Date()
        let schedule = CheckInSchedule(enabled: true, repetition: .weekly, weekday: 4, hour: 19, minute: 25)
        try store.save(schedule)
        try store.saveRecord(on: now, status: .completed, answer: .partial)
        let reopened = CheckInStore(url: url, notifications: notifications)
        #expect(reopened.schedule == schedule)
        #expect(reopened.record(on: now)?.answer == .partial)
        try reopened.saveRecord(on: now, status: .skipped, answer: .rested)
        let skipped = CheckInStore(url: url, notifications: notifications)
        #expect(skipped.record(on: now)?.status == .skipped)
        #expect(skipped.record(on: now)?.answer == nil)
        let previousDay = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        #expect(skipped.record(on: previousDay) == nil)
    }

    @Test("Failed file write leaves committed settings and records unchanged")
    func failedWrite() throws {
        let url = testFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = CheckInStore(url: url, notifications: CheckInTestNotificationCenter())
        try FileManager.default.removeItem(at: url.deletingLastPathComponent())
        try Data().write(to: url.deletingLastPathComponent())
        #expect(throws: (any Error).self) { try store.save(CheckInSchedule(enabled: true)) }
        #expect(store.schedule == CheckInSchedule())
        #expect(throws: (any Error).self) { try store.saveRecord(on: .now, status: .completed, answer: .rested) }
        #expect(store.record(on: .now) == nil)
    }

    @Test("Unsupported and invalid contents are preserved when cancelling an obsolete reminder")
    func corruptState() async throws {
        let url = testFile()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let oldData = Data("{\"version\": 3}".utf8)
        try oldData.write(to: url)
        let notifications = CheckInTestNotificationCenter()
        let scheduler = CheckInNotificationScheduler(notifications: notifications)
        _ = await scheduler.refresh(CheckInSchedule(enabled: true), requestPermission: false)
        let store = CheckInStore(url: url, notifications: notifications)
        #expect(store.readUnavailable)
        await store.retryRead()
        #expect(store.readUnavailable)
        #expect(throws: (any Error).self) { try store.save(CheckInSchedule(enabled: true)) }
        await store.cancelReminderWhenStorageUnavailable()
        #expect(notifications.requests.isEmpty)
        #expect(store.notificationStatus == .off)
        #expect(try Data(contentsOf: url) == oldData)
    }

    @Test("Draft estimate changes with recurrence while disabled drafts have no date")
    func draftEstimate() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 18)))
        var schedule = CheckInSchedule(enabled: true, hour: 20, minute: 30)
        let daily = try #require(schedule.expectedNextDate(after: now, calendar: calendar))
        #expect(calendar.isDate(daily, inSameDayAs: now))
        #expect(calendar.component(.hour, from: daily) == 20)
        schedule.repetition = .weekly
        schedule.weekday = 2
        let weekly = try #require(schedule.expectedNextDate(after: now, calendar: calendar))
        #expect(calendar.component(.weekday, from: weekly) == 2)
        #expect(weekly > daily)
        schedule.enabled = false
        #expect(schedule.expectedNextDate(after: now, calendar: calendar) == nil)
    }

    @Test("Habit progress reflects actual goals and exercise-backed auto-link")
    func habitEvidence() {
        let day = Date()
        let partial = HabitDefinition(name: "Reading", iconCategory: .health, habitType: .duration,
                                      goalValue: 30, goalUnit: nil, frequency: .daily)
        let log = HabitLog(date: day, value: 10)
        log.habitDefinition = partial
        let exercise = HabitDefinition(name: "Exercise", iconCategory: .health, habitType: .check,
                                       goalValue: 1, goalUnit: nil, frequency: .daily,
                                       isAutoLinked: true, autoLinkSource: "exercise")
        let workout = LifeJournalWorkout(id: "workout", title: "Walking", date: day, duration: 600, fromHealth: true)
        let evidence = CheckInEvidence.habitRows(definitions: [partial, exercise], logs: [log], workouts: [workout], day: day)
        #expect(evidence.first { $0.id == partial.id }?.completed == false)
        #expect(evidence.first { $0.id == exercise.id }?.completed == true)
        #expect(CheckInEvidence.formattedDuration(.infinity) == "—")
        #expect(CheckInEvidence.formattedDuration(1e100) == "—")
    }

    @Test("Daily and weekly schedule changes are verified by the pending request")
    func pendingRequest() async throws {
        let notifications = CheckInTestNotificationCenter()
        let scheduler = CheckInNotificationScheduler(notifications: notifications)
        let unrelated = UNNotificationRequest(identifier: "daily-digest", content: UNMutableNotificationContent(), trigger: nil)
        notifications.requests = [unrelated]

        let daily = CheckInSchedule(enabled: true, hour: 20, minute: 30)
        let result = await scheduler.refresh(daily, requestPermission: false)
        guard case .scheduled(let next) = result else {
            Issue.record("Daily notification was not verified")
            return
        }
        #expect(next > .now)

        let weekly = CheckInSchedule(enabled: true, repetition: .weekly, weekday: 4, hour: 17, minute: 15)
        let weeklyResult = await scheduler.refresh(weekly, requestPermission: false)
        guard case .scheduled(let next) = weeklyResult else {
            Issue.record("Weekly notification was not verified")
            return
        }
        let date = calendar.dateComponents([.weekday, .hour, .minute], from: next)
        #expect(date.weekday == weekly.weekday)
        #expect(date.hour == weekly.hour)
        #expect(date.minute == weekly.minute)
        let request = try #require(notifications.requests.first { $0.identifier == CheckInNotificationScheduler.identifier })
        #expect(NotificationResponsePayload(userInfo: request.content.userInfo).routeKind == NotificationRoute.checkIn.destination.rawValue)
        #expect(await scheduler.refresh(CheckInSchedule(), requestPermission: false) == .off)
        #expect(notifications.requests.map(\.identifier) == ["daily-digest"])
    }

    @Test("Disabled schedule still reports denied authorization for the draft editor")
    func deniedWhenDisabled() async {
        let url = testFile()
        let store = CheckInStore(url: url, notifications: CheckInTestNotificationCenter(authorization: .denied))
        await store.refreshSchedule()
        #expect(store.notificationStatus == .off)
        #expect(store.notificationsDenied)
    }

    @Test("Saving a completed or skipped check-in suppresses a pending same-day alert",
          arguments: [CheckInRecord.Status.completed, .skipped])
    func suppressesRecordedDay(status: CheckInRecord.Status) async throws {
        let url = testFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let notifications = CheckInTestNotificationCenter()
        let store = CheckInStore(url: url, notifications: notifications)
        try store.save(CheckInSchedule(enabled: true, hour: 23, minute: 59))
        await store.refreshSchedule()
        try store.saveRecord(on: .now, status: status, answer: nil)
        await store.refreshSchedule()
        guard case .scheduled(let next) = store.notificationStatus else {
            Issue.record("Expected a verified future check-in")
            return
        }
        #expect(!Calendar.current.isDateInToday(next))
        for request in notifications.requests {
            let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
            let date = try #require(trigger.nextTriggerDate())
            #expect(!Calendar.current.isDateInToday(date))
        }
    }

    @Test("Only the recorded occurrence is skipped and refresh restores one repeating request",
          arguments: [CheckInSchedule.Repetition.daily, .weekly])
    func rollingSchedule(repetition: CheckInSchedule.Repetition) async throws {
        let notifications = CheckInTestNotificationCenter()
        let scheduler = CheckInNotificationScheduler(notifications: notifications)
        let schedule = CheckInSchedule(enabled: true, repetition: repetition, weekday: 4, hour: 18, minute: 30)
        guard case .scheduled(let first) = await scheduler.refresh(schedule, requestPermission: false) else {
            Issue.record("Missing original repeating request")
            return
        }
        let skipped = await scheduler.refresh(schedule, requestPermission: false, recordedDay: first)
        let next = try #require(schedule.expectedNextDate(after: first))
        #expect(skipped == .scheduled(next))
        let originals = notifications.requests.map { $0.content.title }
        #expect(originals.count == 7)
        #expect(Set(originals).count > 1)
        #expect(notifications.requests.allSatisfy { $0.trigger?.repeats == false })
        #expect(Set(notifications.requests.map(\.identifier)).count == originals.count)
        #expect(await scheduler.refresh(schedule, requestPermission: false, recordedDay: first) == skipped)
        #expect(notifications.requests.map { $0.content.title } == originals)

        _ = await scheduler.refresh(schedule, requestPermission: false)
        #expect(notifications.requests.count == 1)
        #expect(notifications.requests.first?.trigger?.repeats == true)
    }

    @Test("One-off check-ins respect shared pending capacity and all are cancelled when denied")
    func pendingCapacity() async throws {
        let notifications = CheckInTestNotificationCenter()
        let scheduler = CheckInNotificationScheduler(notifications: notifications)
        let schedule = CheckInSchedule(enabled: true)
        let first = try #require(schedule.expectedNextDate())
        let others = (0..<62).map { UNNotificationRequest(identifier: "other.\($0)", content: UNMutableNotificationContent(), trigger: nil) }
        notifications.requests = others
        _ = await scheduler.refresh(schedule, requestPermission: false, recordedDay: first)
        #expect(notifications.requests.count == 64)
        notifications.authorization = .denied
        #expect(await scheduler.refresh(schedule, requestPermission: false) == .denied)
        #expect(notifications.requests.map(\.identifier) == others.map(\.identifier))
    }

    @Test("Denied authorization and failed pending readback never claim an alert is scheduled")
    func deniedOrUnverified() async {
        let notifications = CheckInTestNotificationCenter(authorization: .denied)
        let scheduler = CheckInNotificationScheduler(notifications: notifications)
        let schedule = CheckInSchedule(enabled: true)
        #expect(await scheduler.refresh(schedule, requestPermission: true) == .denied)
        #expect(notifications.requests.isEmpty)
        notifications.authorization = .authorized
        notifications.discardAddedRequest = true
        #expect(await scheduler.refresh(schedule, requestPermission: true) == .unavailable)
        notifications.discardAddedRequest = false
        notifications.failsToAdd = true
        #expect(await scheduler.refresh(schedule, requestPermission: true) == .unavailable)
    }
}
