import Foundation
import Testing
@testable import DUNE

@Suite("Cumulative stress day")
struct CumulativeStressDayTests {
    @Test("Hours preserve true zero, skip invalid and future saved values, and include the last slot")
    func scoreSlots() throws {
        let (calendar, day) = try makeDay(month: 12, day: 13)
        let clock = day.start.addingTimeInterval(14.5 * 3_600)
        let result = CumulativeStressDay(
            day: day, reference: clock, calendar: calendar,
            scores: .loaded([
                .init(date: day.start, value: 0),
                .init(date: day.start.addingTimeInterval(3_600), value: .nan),
                .init(date: day.start.addingTimeInterval(14 * 3_600), value: 48),
                .init(date: day.start.addingTimeInterval(15 * 3_600), value: 55),
                .init(date: day.end, value: 66)
            ]),
            workouts: .unavailable, hrv: .failed
        )
        #expect(result.hours.count == 24)
        #expect(result.windowCount == 4)
        #expect(result.hours[0].score == 0)
        #expect(result.hours[1].score == nil)
        #expect(result.hours[15].score == nil)
        #expect(result.hours[15].isFuture)
        #expect(result.initialHour?.index == 14)
        #expect(result.hrv.didFail)
        #expect(result.workouts.value == nil)
    }

    @Test("Fall-back has two distinct 1 a.m. hours and spring-forward omits 2 a.m.")
    func daylightSavingBoundaries() throws {
        let (calendar, fall) = try makeDay(month: 11, day: 1)
        let (_, spring) = try makeDay(month: 3, day: 8)
        func build(_ day: DateInterval) -> CumulativeStressDay {
            CumulativeStressDay(day: day, reference: day.end, calendar: calendar,
                                scores: .loaded([]), workouts: .loaded([]), hrv: .loaded([]))
        }
        let fallDay = build(fall)
        let repeated = fallDay.hours.filter { calendar.component(.hour, from: $0.id) == 1 }
        #expect(repeated.count == 2)
        #expect(Set(repeated.map(\.id)).count == 2)
        #expect(fallDay.window(4).count == 1)
        let springDay = build(spring)
        #expect(springDay.hours.count == 23)
        #expect(!springDay.hours.contains { calendar.component(.hour, from: $0.id) == 2 })
    }

    @Test("Half-open workouts and raw HRV have independent timestamps")
    func matchingRecords() throws {
        let (calendar, day) = try makeDay(month: 12, day: 13)
        let start = day.start.addingTimeInterval(13 * 3_600)
        let end = start.addingTimeInterval(3_600)
        let crossing = DateInterval(start: start.addingTimeInterval(-600), end: start.addingTimeInterval(1_260))
        let touching = DateInterval(start: end, duration: 900)
        let result = CumulativeStressDay(
            day: day, reference: end, calendar: calendar, scores: .loaded([]),
            workouts: .loaded([
                .init(id: UUID(), name: "Crosses hour", interval: crossing, source: nil),
                .init(id: UUID(), name: "Starts at end", interval: touching, source: nil)
            ]),
            hrv: .loaded([
                .init(source: "Watch", device: nil, value: 42, start: start, end: start, receivedAt: nil),
                .init(source: "Watch", device: nil, value: 51, start: end, end: end, receivedAt: nil)
            ])
        )
        let hour = result.hours[13]
        #expect(result.workouts(overlapping: hour.interval).map(\.name) == ["Crosses hour"])
        #expect(CumulativeStressDay.overlap(crossing, hour.interval)?.duration == 1_260)
        #expect(CumulativeStressDay.overlap(touching, hour.interval) == nil)
        #expect(result.latestHRV(in: hour)?.value == 42)
        #expect(hour.score == nil)
    }

    private func makeDay(month: Int, day: Int) throws -> (Calendar, DateInterval) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let date = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
        return (calendar, try #require(calendar.dateInterval(of: .day, for: date)))
    }
}
