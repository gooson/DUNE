import Foundation
import Testing
@testable import DUNE

@Suite("TodayInsight")
struct TodayInsightTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return value
    }

    private func time(_ hour: Int, _ minute: Int = 0, day: Int = 16) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day,
                                           hour: hour, minute: minute))!
    }

    private func workout(_ id: String, start: Date, end: Date?, duration: TimeInterval? = nil) -> TodayInsight.Workout {
        .init(id: id, title: id, start: start, end: end, duration: duration,
              distance: nil, source: nil)
    }

    private func focus(now: Date, day: Date? = nil,
                       workouts: [TodayInsight.Workout] = [],
                       completion: TodayInsight.Completion? = nil,
                       steps: Double? = nil, partial: Bool = false) -> TodayInsight.Focus {
        TodayInsight.focus(day: day ?? now, now: now, calendar: calendar,
                           workouts: workouts, completion: completion,
                           steps: steps, partial: partial)
    }

    @Test("A past selection always shows its sleep or history focus")
    func pastDay() {
        let row = workout("past", start: time(10, day: 15), end: time(11, day: 15))
        #expect(focus(now: time(18), day: time(12, day: 15), workouts: [row]) == .sleep)
    }

    @Test("A Watch end waits for its matching confirmed record")
    func pendingAndMatching() {
        let signal = TodayInsight.Completion(start: time(12), end: time(12, 42))
        let other = workout("other", start: time(12, 10), end: time(12, 45))
        let matching = workout("match", start: time(12).addingTimeInterval(20), end: time(12, 42))
        #expect(focus(now: time(12, 47), workouts: [other], completion: signal) == .pending(signal))
        #expect(focus(now: time(12, 47), workouts: [other, matching], completion: signal) == .workout(matching))
    }

    @Test("A definitely later workout supersedes an older Watch signal")
    func newerSession() {
        let signal = TodayInsight.Completion(start: time(12), end: time(12, 30))
        let later = workout("later", start: time(12, 40), end: time(13))
        #expect(focus(now: time(13, 5), workouts: [later], completion: signal) == .workout(later))
    }

    @Test("The signal window ends at 60 minutes and at local midnight")
    func signalWindow() {
        let signal = TodayInsight.Completion(start: time(12), end: time(12, 30))
        #expect(focus(now: time(13, 30), completion: signal) == .pending(signal))
        #expect(focus(now: time(13, 31), completion: signal) == .sleep)
        let late = TodayInsight.Completion(start: time(23), end: time(23, 50))
        #expect(focus(now: time(0, 10, day: 17), completion: late) == .sleep)
    }

    @Test("A workout that ends after midnight is eligible on its completion day")
    func endsAfterMidnight() {
        let start = time(23, 45, day: 15)
        let end = time(0, 15)
        let signal = TodayInsight.Completion(start: start, end: end)
        let row = workout("overnight", start: start, end: end, duration: 30 * 60)
        #expect(focus(now: time(0, 16), completion: signal) == .pending(signal))
        #expect(focus(now: time(0, 16), workouts: [row], completion: signal) == .workout(row))
    }

    @Test("Evening aggregates only confirmed same-day records and valid values")
    func evening() {
        let a = workout("a", start: time(10), end: time(10, 32), duration: 32 * 60)
        let b = workout("b", start: time(11), end: time(11, 18), duration: 18 * 60)
        let unknown = workout("unknown", start: time(12), end: time(12, 10))
        let future = workout("future", start: time(21), end: time(21, 30), duration: 30 * 60)
        let previous = workout("previous", start: time(9, day: 15), end: time(10, day: 15), duration: 60)
        let result = focus(now: time(20, 35), workouts: [future, b, previous, unknown, a],
                           steps: 8_426, partial: true)
        #expect(result == .activity(.init(workouts: [a, b, unknown], steps: 8_426,
                                          totalDuration: 50 * 60, partial: true)))
    }

    @Test("Unknown duration and invalid steps remain absent")
    func absentValues() {
        let row = workout("row", start: time(10), end: time(11), duration: .nan)
        let result = TodayInsight.activity(day: time(18), asOf: time(18), calendar: calendar,
                                           workouts: [row], steps: .infinity, partial: false)
        #expect(result.workouts.count == 1)
        #expect(result.steps == nil)
        #expect(result.totalDuration == nil)
        #expect(result.partial)
    }

    @Test("Unfinished and future records cannot become the latest workout")
    func unconfirmed() {
        let unfinished = workout("unfinished", start: time(12), end: nil)
        let future = workout("future", start: time(12), end: time(14))
        #expect(focus(now: time(13), workouts: [unfinished, future]) == .sleep)
    }

    @Test("An adopted row without an end can count toward the day without a made-up timestamp")
    func adoptedRecordWithoutEnd() {
        let row = workout("saved", start: time(10), end: nil)
        let activity = TodayInsight.activity(day: time(18), asOf: time(18), calendar: calendar,
                                             workouts: [row], steps: nil, partial: false)
        #expect(activity.workouts == [row])
        #expect(activity.totalDuration == nil)
        #expect(activity.partial)
    }
}
