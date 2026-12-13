import Foundation
import Testing
@testable import DUNE

@Suite("TodayEnergyWindow")
struct TodayEnergyTests {
    private var utc: Calendar { calendar(in: "UTC") }

    @MainActor
    @Test("A local timed workout continues across the displayed opening boundary")
    func localWorkoutOverlap() throws {
        let nextDay = date(2026, 12, 13, 14, in: utc)
        let window = try #require(TodayEnergyWindow(day: nextDay, now: nextDay, calendar: utc))
        let start = window.interval.start.addingTimeInterval(-600)
        let record = ExerciseRecord(date: start, exerciseType: "Walking", duration: 1200)
        let item = WorkoutCalendarActuals.Item(id: "local", date: start, record: record,
                                               workout: nil, linkedRecordIDs: [record.id])
        let row = TodayTimeline.Row(id: "workout-local", time: start,
                                    record: .workout(item, linkedToPlan: false))
        let observation = try #require(TodayEnergyObservation(row: row))

        #expect(observation.end == window.interval.start.addingTimeInterval(600))
        #expect(window.contains(start: observation.start, end: observation.end))
    }

    @MainActor
    @Test("An older workout with only a recorded duration still contributes to the estimate")
    func undatedWorkoutEndStillContributes() throws {
        let now = date(2026, 12, 13, 10, in: utc)
        let day = utc.startOfDay(for: now)
        let wake = date(2026, 12, 13, 8, in: utc)
        let start = date(2026, 12, 13, 9, in: utc)
        let interval = try #require(utc.dateInterval(of: .day, for: day))
        let window = try #require(TodayEnergyWindow(day: day, now: now, calendar: utc))
        let workout = WorkoutSummary(id: "recorded-duration", type: "Walking", activityType: .walking,
                                     duration: 1_800, calories: nil, distance: nil, date: start)
        let timeline = TodayTimeline(interval: interval, calendar: utc, now: now,
                                     sleep: [.init(start: day, end: wake, minutes: 480)],
                                     records: [], workouts: [workout], plan: WeeklyWorkoutPlan(),
                                     templates: [], habitLogs: [], tombstones: [])

        #expect(timeline.energyEstimate(in: window)?.latest?.percent == 88)
        let observations = timeline.timed.compactMap(TodayEnergyObservation.init).filter { !$0.isSleep }
        #expect(observations.first?.end == start)
    }

    @Test("A past day spans the previous 22:00 through the next midnight")
    func completeDay() throws {
        let day = date(2026, 12, 10, 15, in: utc)
        let now = date(2026, 12, 13, 12, in: utc)

        let window = try #require(TodayEnergyWindow(day: day, now: now, calendar: utc))

        #expect(window.midnight == date(2026, 12, 10, 0, in: utc))
        #expect(window.interval.start == date(2026, 12, 9, 22, in: utc))
        #expect(window.interval.end == date(2026, 12, 11, 0, in: utc))
        #expect(window.periods.map(\.id) == [.night, .morning, .afternoon, .evening])
        #expect(window.periods.map(\.interval.end) == [
            date(2026, 12, 10, 6, in: utc),
            date(2026, 12, 10, 12, in: utc),
            date(2026, 12, 10, 18, in: utc),
            date(2026, 12, 11, 0, in: utc),
        ])
    }

    @Test("Current day stops at now and keeps only positive-length periods")
    func clippedCurrentDay() throws {
        let day = date(2026, 12, 10, 0, in: utc)
        let now = date(2026, 12, 10, 12, in: utc)

        let window = try #require(TodayEnergyWindow(day: day, now: now, calendar: utc))

        #expect(window.interval.end == now)
        #expect(window.periods.map(\.id) == [.night, .morning])
        #expect(window.periods.last?.interval.end == now)
    }

    @Test("At midnight only the night period is available")
    func nowAtMidnight() throws {
        let now = date(2026, 12, 10, 0, in: utc)

        let window = try #require(TodayEnergyWindow(day: now, now: now, calendar: utc))

        #expect(window.periods.map(\.id) == [.night])
        #expect(window.periods[0].interval.start == date(2026, 12, 9, 22, in: utc))
        #expect(window.periods[0].interval.end == now)
    }

    @Test("A future local date has no observation window")
    func futureDay() {
        let now = date(2026, 12, 10, 23, in: utc)
        let future = date(2026, 12, 11, 0, in: utc)

        #expect(TodayEnergyWindow(day: future, now: now, calendar: utc)?.interval == nil)
    }

    @Test("Point and duration samples use half-open overlap rules")
    func sampleBoundaries() throws {
        let day = date(2026, 12, 10, 0, in: utc)
        let cutoff = date(2026, 12, 10, 12, in: utc)
        let window = try #require(TodayEnergyWindow(day: day, now: cutoff, calendar: utc))
        let start = window.interval.start
        let morning = date(2026, 12, 10, 6, in: utc)

        #expect(window.contains(start: start, end: start))
        #expect(!window.contains(start: cutoff, end: cutoff))
        #expect(!window.contains(start: start.addingTimeInterval(-3600), end: start))
        #expect(window.contains(start: start.addingTimeInterval(-3600), end: start.addingTimeInterval(1)))
        #expect(!window.contains(start: cutoff, end: cutoff.addingTimeInterval(1)))
        #expect(!window.contains(start: cutoff, end: start))
        #expect(!window.periods[0].contains(start: morning, end: morning))
        #expect(window.periods[1].contains(start: morning, end: morning))
    }

    @Test("Spring daylight saving transition uses local 06:00 and a seven-hour night")
    func springDaylightSaving() throws {
        let losAngeles = calendar(in: "America/Los_Angeles")
        let day = date(2026, 3, 8, 12, in: losAngeles)
        let now = date(2026, 3, 9, 12, in: losAngeles)

        let window = try #require(TodayEnergyWindow(day: day, now: now, calendar: losAngeles))

        #expect(window.periods[0].interval.start == date(2026, 3, 7, 22, in: losAngeles))
        #expect(window.periods[0].interval.end == date(2026, 3, 8, 6, in: losAngeles))
        #expect(window.periods[0].interval.duration == 7 * 3600)
        #expect(window.interval.end == date(2026, 3, 9, 0, in: losAngeles))
    }

    @Test("Fall daylight saving transition gives the night period nine hours")
    func fallDaylightSaving() throws {
        let losAngeles = calendar(in: "America/Los_Angeles")
        let day = date(2026, 11, 1, 12, in: losAngeles)
        let now = date(2026, 11, 2, 12, in: losAngeles)

        let window = try #require(TodayEnergyWindow(day: day, now: now, calendar: losAngeles))

        #expect(window.periods[0].interval.duration == 9 * 3600)
        #expect(window.periods[1].interval.start == date(2026, 11, 1, 6, in: losAngeles))
    }

    private func calendar(in timeZoneID: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneID)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
