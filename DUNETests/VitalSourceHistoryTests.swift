import Foundation
import Testing
@testable import DUNE

@Suite("Wellness vital source history")
struct VitalSourceHistoryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }

    private func day(_ offset: Int, _ value: Double, seconds: Double = 0) -> VitalSourceDay {
        let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
        return VitalSourceDay(day: date, value: value, measuredAt: date.addingTimeInterval(seconds),
                              adopted: [], overlaps: [])
    }

    @Test func interpolatesPersonalRangeAcrossDistinctCalendarDays() throws {
        let samples = (0..<11).map { day(-$0, Double(40 + $0)) }
        let history = VitalSourceHistory(days: samples + [day(-28, 300), day(0, 41, seconds: 1)],
                                        now: now, calendar: calendar)
        let range = try #require(history.range)
        #expect(range == 41...49)
        #expect(history.measuredDays == 11)
        #expect(history.latest?.value == 41)
        #expect(!history.isStale)
    }

    @Test func preservesMissingDaysAndStaleValueWhileBaselineForms() {
        let history = VitalSourceHistory(days: [day(-2, 44), day(-5, 43), day(-27, 41)],
                                        now: now, calendar: calendar)
        #expect(history.isStale)
        #expect(history.range == nil)
        #expect(history.measuredDays == 3)
        #expect(history.week.map(\.value) == [nil, 43, nil, nil, 44, nil, nil])
    }

    @Test func separatesOldRecordFromMissingAndFiltersInvalidReadings() {
        let invalid = [day(0, .nan), day(0, 0), day(1, 42)]
        let empty = VitalSourceHistory(days: invalid, now: now, calendar: calendar)
        #expect(empty.latest == nil)
        #expect(!empty.isStale)
        let old = VitalSourceHistory(days: invalid + [day(-90, 44)], now: now, calendar: calendar)
        #expect(old.latest?.value == 44)
        #expect(old.isStale)
        #expect(old.measuredDays == 0)
        #expect(old.week.allSatisfy { $0.value == nil })
    }

    @Test func opensRangeAtSevenMeasuredDaysIncludingConstantSeries() {
        let week = (0..<7).map { day(-$0, 55) }
        #expect(VitalSourceHistory(days: Array(week.dropLast()), now: now, calendar: calendar).range == nil)
        #expect(VitalSourceHistory(days: week, now: now, calendar: calendar).range == 55...55)
    }
}
