import Foundation
import Testing
import UserNotifications
@testable import DUNE

@Suite("CompetitionReminderScheduler")
@MainActor
struct CompetitionReminderSchedulerTests {
    @Test("Each league reminder rotates by its next Korean delivery week, with stable retries")
    func weeklyCopy() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-21T16:00:00Z"))
        let nextWeek = try #require(Calendar.current.date(byAdding: .day, value: 7, to: now))
        let current = CompetitionReminderScheduler.makeRequests(now: now)
        let retry = CompetitionReminderScheduler.makeRequests(now: now)
        let next = CompetitionReminderScheduler.makeRequests(now: nextWeek)
        for index in current.indices {
            #expect(current[index].content.title == retry[index].content.title)
            #expect(current[index].content.title != next[index].content.title)
            #expect(current[index].content.body != next[index].content.body)
        }
    }

    @Test("Weekly requests repeat at KST Monday midnight and Sunday noon and route to the league")
    func kstRequests() throws {
        let requests = CompetitionReminderScheduler.makeRequests()
        #expect(requests.map(\.identifier) == [
            CompetitionReminderScheduler.mondayID, CompetitionReminderScheduler.sundayID
        ])
        let expected: [(Int, Int)] = [(2, 0), (1, 12)]
        for (request, (weekday, hour)) in zip(requests, expected) {
            let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
            let components = trigger.dateComponents
            #expect(trigger.repeats)
            #expect(components.calendar?.identifier == .gregorian)
            #expect(components.calendar?.timeZone.secondsFromGMT() == 9 * 3600)
            #expect(components.timeZone?.secondsFromGMT() == 9 * 3600)
            #expect(components.weekday == weekday)
            #expect(components.hour == hour)
            #expect(components.minute == 0)
            #expect(NotificationResponsePayload(userInfo: request.content.userInfo).routeKind
                == NotificationRoute.competition.destination.rawValue)
            #expect(!request.content.title.isEmpty)
            #expect(!request.content.body.isEmpty)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 9 * 3600))
        let start = try #require(ISO8601DateFormatter().date(from: "2026-12-20T15:00:00Z"))
        let monday = try #require(calendar.nextDate(
            after: start, matching: (requests[0].trigger as! UNCalendarNotificationTrigger).dateComponents,
            matchingPolicy: .nextTime
        ))
        let sunday = try #require(calendar.nextDate(
            after: start, matching: (requests[1].trigger as! UNCalendarNotificationTrigger).dateComponents,
            matchingPolicy: .nextTime
        ))
        #expect(ISO8601DateFormatter().string(from: monday) == "2026-12-27T15:00:00Z")
        #expect(ISO8601DateFormatter().string(from: sunday) == "2026-12-27T03:00:00Z")
    }
}
