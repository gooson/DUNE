import Foundation
import Testing
@testable import DUNE

@Suite("NightlyBedtimePlan")
struct NightlyBedtimePlanTests {
    private func calendar(_ timeZone: String = "Asia/Seoul") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test("Default plan crosses midnight with calendar dates")
    func defaultCrossesMidnight() throws {
        let cal = calendar()
        let now = date(2026, 12, 13, 12, 0, calendar: cal)

        let schedule = try #require(NightlyBedtimePlan().schedule(now: now, calendar: cal))

        #expect(schedule.wake == date(2026, 12, 14, 6, 45, calendar: cal))
        #expect(schedule.bedtime == date(2026, 12, 13, 23, 15, calendar: cal))
        #expect(schedule.reminder == date(2026, 12, 13, 22, 45, calendar: cal))
    }

    @Test("The upcoming night remains anchored to tomorrow even when preparation is past")
    func pastReminderIsReturnedForStatus() throws {
        let cal = calendar()
        let now = date(2026, 12, 13, 23, 0, calendar: cal)

        let schedule = try #require(NightlyBedtimePlan().schedule(now: now, calendar: cal))

        #expect(schedule.reminder < now)
        #expect(schedule.wake == date(2026, 12, 14, 6, 45, calendar: cal))
    }

    @Test("Boundaries accept one minute sleep and zero lead")
    func validBoundaries() throws {
        let cal = calendar()
        let now = date(2026, 12, 13, 12, 0, calendar: cal)
        let plan = NightlyBedtimePlan(sleepMinutes: 1, wakeMinutes: 0, leadMinutes: 0)

        let schedule = try #require(plan.schedule(now: now, calendar: cal))

        #expect(schedule.wake == date(2026, 12, 14, 0, 0, calendar: cal))
        #expect(schedule.bedtime == schedule.reminder)
        #expect(schedule.wake.timeIntervalSince(schedule.bedtime) == 60)
    }

    @Test("Invalid plan minutes have no schedule", arguments: [
        NightlyBedtimePlan(sleepMinutes: 0),
        NightlyBedtimePlan(sleepMinutes: 1_441),
        NightlyBedtimePlan(wakeMinutes: -1),
        NightlyBedtimePlan(wakeMinutes: 1_440),
        NightlyBedtimePlan(leadMinutes: -1),
        NightlyBedtimePlan(leadMinutes: 1_440)
    ])
    func invalidBounds(plan: NightlyBedtimePlan) {
        #expect(plan.schedule(now: Date(), calendar: calendar()) == nil)
    }

    @Test("Spring daylight saving transition preserves the elapsed sleep target")
    func springDST() throws {
        let cal = calendar("America/Los_Angeles")
        let now = date(2026, 3, 7, 12, 0, calendar: cal)

        let schedule = try #require(NightlyBedtimePlan().schedule(now: now, calendar: cal))

        #expect(schedule.wake == date(2026, 3, 8, 6, 45, calendar: cal))
        #expect(schedule.wake.timeIntervalSince(schedule.bedtime) == 450 * 60)
        #expect(schedule.bedtime.timeIntervalSince(schedule.reminder) == 30 * 60)
    }

    @Test("Autumn daylight saving transition preserves the elapsed sleep target")
    func autumnDST() throws {
        let cal = calendar("America/Los_Angeles")
        let now = date(2026, 10, 31, 12, 0, calendar: cal)

        let schedule = try #require(NightlyBedtimePlan().schedule(now: now, calendar: cal))

        #expect(schedule.wake == date(2026, 11, 1, 6, 45, calendar: cal))
        #expect(schedule.wake.timeIntervalSince(schedule.bedtime) == 450 * 60)
        #expect(schedule.bedtime.timeIntervalSince(schedule.reminder) == 30 * 60)
    }
}
