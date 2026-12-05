import Foundation
import Testing
@testable import DUNE

@Suite("Habit and next-day comparison")
@MainActor
struct HabitComparisonTests {
    @Test("Five paired days in each group unlock averages and difference")
    func minimumAndAverages() throws {
        let calendar = utc
        let now = date(2026, 12, 6, hour: 15, calendar: calendar)
        let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
        let habits = (1...10).map { offset -> HabitComparison.HabitDay in
            .init(day: day(-offset, from: now, calendar: calendar),
                  state: offset <= 5 ? .done : .notDone)
        }
        let readings = (0..<10).map { offset -> HabitComparison.Measurement in
            .init(date: day(-offset, from: now, calendar: calendar), value: offset < 5 ? 430 : 400)
        }

        let nine = window.compare(habits: habits, measurements: Array(readings.dropLast()), metric: .sleep)
        #expect(nine.doneCount == 5)
        #expect(nine.notDoneCount == 4)
        #expect(nine.summary == nil)

        let ten = window.compare(habits: habits, measurements: readings, metric: .sleep)
        let summary = try #require(ten.summary)
        #expect(ten.doneCount == 5)
        #expect(ten.notDoneCount == 5)
        #expect(summary.doneAverage == 430)
        #expect(summary.notDoneAverage == 400)
        #expect(summary.difference == 30)
    }

    @Test("The window starts 59 outcome days ago and stops at the reference instant")
    func outcomeWindow() throws {
        let calendar = utc
        let now = date(2026, 12, 6, hour: 15, calendar: calendar)
        let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
        let offsets = [-61, -60, -1, 0]
        let habits = offsets.map { HabitComparison.HabitDay(
            day: day($0, from: now, calendar: calendar), state: .done
        ) }
        let measurements = [-60, -59, 0, 1].map {
            HabitComparison.Measurement(date: day($0, from: now, calendar: calendar), value: 300)
        } + [.init(date: now.addingTimeInterval(1), value: 400)]

        let result = window.compare(habits: habits, measurements: measurements, metric: .sleep)
        #expect(result.pairs.map(\.id) == [day(0, from: now, calendar: calendar), window.firstOutcomeDay])
        #expect(result.pairs.map(\.habit.day) == [day(-1, from: now, calendar: calendar), window.firstHabitDay])
        #expect(result.pairs.map(\.measurement.value) == [300, 300])
    }

    @Test("Sleep uses the stored wake day even if the final stage was before midnight")
    func logicalWakeDayAtWindowBoundary() throws {
        let calendar = utc
        let now = date(2026, 12, 6, hour: 15, calendar: calendar)
        let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
        let first = window.firstOutcomeDay
        let finalStage = first.addingTimeInterval(-60)
        let result = window.compare(
            habits: [.init(day: window.firstHabitDay, state: .done)],
            measurements: [.init(date: finalStage, value: 90, outcomeDay: first)],
            metric: .sleep
        )
        #expect(result.pairs.first?.habit.day == window.firstHabitDay)
        #expect(result.pairs.first?.outcomeDay == first)
        #expect(result.pairs.first?.measurement.date == finalStage)
    }

    @Test("Calendar matching survives both daylight saving transitions")
    func daylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        for (month, transitionDay) in [(3, 8), (11, 1)] {
            let now = date(2026, month, transitionDay + 2, hour: 12, calendar: calendar)
            let transition = date(2026, month, transitionDay, calendar: calendar)
            let dayAfter = date(2026, month, transitionDay + 1, calendar: calendar)
            #expect(dayAfter.timeIntervalSince(transition) != 86_400)
            let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
            let result = window.compare(
                habits: [.init(day: transition, state: .notDone)],
                measurements: [.init(date: dayAfter.addingTimeInterval(600), value: 80)],
                metric: .condition
            )
            #expect(result.pairs.first?.habit.day == transition)
            #expect(result.pairs.first?.outcomeDay == dayAfter)
            #expect(result.notDoneCount == 1)
        }
    }

    @Test("Missing measurements and missing habits do not enter either group")
    func missingRecordsAndMeasuredZero() throws {
        let calendar = utc
        let now = date(2026, 12, 6, hour: 15, calendar: calendar)
        let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
        let habits = [
            HabitComparison.HabitDay(day: day(-1, from: now, calendar: calendar), state: .done),
            .init(day: day(-3, from: now, calendar: calendar), state: .notDone),
            .init(day: day(-5, from: now, calendar: calendar), state: .notDone),
        ]
        let measurements: [HabitComparison.Measurement] = [
            .init(date: day(0, from: now, calendar: calendar), value: 20),
            .init(date: day(-1, from: now, calendar: calendar), value: 70),
            .init(date: day(-4, from: now, calendar: calendar), value: .nan),
            .init(date: now, value: 0),
        ]

        let condition = window.compare(habits: habits, measurements: measurements, metric: .condition)
        #expect(condition.pairs.map(\.measurement.value) == [0])
        #expect(condition.doneCount == 1)
        #expect(condition.notDoneCount == 0)

        let sleep = window.compare(habits: habits, measurements: [.init(date: now, value: 0)], metric: .sleep)
        #expect(sleep.pairs.isEmpty)
    }

    @Test("Only confirmed manual days survive CloudKit replacement and duplicate inputs")
    func explicitNoAndLegacyRecords() throws {
        let calendar = Calendar.current
        let now = Date()
        let window = try #require(HabitComparison.Window(referenceDate: now, calendar: calendar))
        let habit = HabitDefinition(name: "Read", iconCategory: .health, habitType: .check,
                                    goalValue: 1, goalUnit: nil, frequency: .daily)
        habit.createdAt = day(-8, from: now, calendar: calendar)
        func log(_ offset: Int, _ value: Double, memo: String? = nil, time: Double = 0, auto: Bool = false) -> HabitLog {
            HabitLog(date: day(offset, from: now, calendar: calendar), value: value,
                     isAutoCompleted: auto, completedAt: now.addingTimeInterval(time), memo: memo)
        }
        // Relationship and query can overlap, or carry distinct writes for the same day.
        let one = log(-1, 1)
        let two = log(-1, 2)
        let replaced = log(-2, 7)
        let cleared = log(-3, 4)
        let prior = log(-9, 1)
        habit.logs = [one, replaced, cleared, prior]
        one.habitDefinition = habit
        two.habitDefinition = habit
        let notDone = log(-2, 0, memo: HabitLogResolution.notDoneMemo, time: 1)
        notDone.habitDefinition = habit
        let tombstone = log(-3, 0, memo: HabitLogResolution.dailyTotalMemo, time: 1)
        tombstone.habitDefinition = habit
        let auto = log(-4, 5, auto: true)
        auto.habitDefinition = habit
        let legacyZero = log(-5, 0)
        legacyZero.habitDefinition = habit
        let invalid = log(-6, .infinity)
        invalid.habitDefinition = habit
        let cycleSkip = log(-7, 0, memo: "[dune-life-cycle-skip]")
        cycleSkip.habitDefinition = habit

        let days = HabitLogResolution.comparisonDays(
            for: habit, queryLogs: [one, two, notDone, tombstone, auto, legacyZero, invalid, cycleSkip], window: window
        ).sorted { $0.day > $1.day }
        #expect(days.map(\.day) == [-1, -2].map { day($0, from: now, calendar: calendar) })
        #expect(days.map(\.state) == [.done, .notDone])
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func day(_ offset: Int, from date: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: date))!
    }
}
