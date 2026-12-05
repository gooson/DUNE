import Foundation
import Testing
@testable import DUNE

@Suite("Today brief evidence and planned workouts")
struct TodayBriefEvidenceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }

    private func reading(_ offset: Int, _ value: Double, time: TimeInterval = 0) -> VitalSourceDay {
        VitalSourceDay(day: day(offset), value: value, measuredAt: day(offset).addingTimeInterval(time),
                       adopted: [], overlaps: [])
    }

    @Test func comparesOnlyMeasuredNightsInPreviousFourteenDays() throws {
        let evidence = TodayBriefEvidence(day: day(0), asOf: now, calendar: calendar,
            sleep: [reading(0, 402), reading(-1, 410), reading(-1, 430, time: 120), reading(-14, 450),
                    reading(-15, 600), reading(-6, .infinity), reading(-4, 0)],
            hrv: [reading(0, 44)], rhr: [])
        let comparison = try #require(evidence.sleepComparison)
        #expect(comparison.averageMinutes == 440)
        #expect(comparison.measuredDays == 2)
        #expect(comparison.differenceMinutes == -38)
    }

    @Test func missingHRVDoesNotHideReadingsAndSettledFailuresRemainDistinct() {
        let evidence = TodayBriefEvidence(day: day(0), asOf: now, calendar: calendar,
            sleep: [reading(0, 402)], hrv: [reading(-1, 44)], rhr: nil)
        #expect(evidence.sleep.reading?.value == 402)
        if case .missing = evidence.hrv {} else { Issue.record("A previous day's HRV must remain missing") }
        if case .unavailable = evidence.restingHeartRate {} else { Issue.record("A failed read must remain unavailable") }
    }

    @Test func historicalSummaryExcludesTodayAndMidnightBoundary() {
        let evidence = TodayBriefEvidence(day: day(-1), asOf: now, calendar: calendar,
            sleep: [reading(0, 420), reading(-1, 390)],
            hrv: [reading(0, 44), reading(-1, 99, time: day(0).timeIntervalSince(day(-1)))],
            rhr: [reading(0, 60), reading(-1, 55)])
        #expect(evidence.sleep.reading?.value == 390)
        #expect(evidence.sleepComparison == nil)
        #expect(evidence.hrv.reading == nil)
        #expect(evidence.restingHeartRate.reading?.value == 55)
    }

    @Test func readinessPreservesZeroAndRejectsOutOfDayFutureOrInvalidScores() {
        #expect(TodaySavedReadiness(value: 0, date: day(-1), day: day(-1), asOf: now, calendar: calendar)?.score == 0)
        #expect(TodaySavedReadiness(value: 76, date: day(0), day: day(-1), asOf: now, calendar: calendar) == nil)
        #expect(TodaySavedReadiness(value: 76, date: now.addingTimeInterval(1), day: day(0),
                                    asOf: now, calendar: calendar) == nil)
        #expect(TodaySavedReadiness(value: .infinity, date: day(-1), day: day(-1), asOf: now, calendar: calendar) == nil)
    }

    @Test func pendingWorkoutsUseSelectedDayAndExcludeCompletedRestAndDeleted() {
        var plan = WeeklyWorkoutPlan()
        let today = WeeklyWorkoutPlan.dayKey(day(0), calendar: calendar)
        let yesterday = WeeklyWorkoutPlan.dayKey(day(-1), calendar: calendar)
        let pending = WeeklyWorkoutPlan.Entry(dayKey: today, templateID: UUID())
        var completed = WeeklyWorkoutPlan.Entry(dayKey: today, routine: .run15)
        completed.completedRecordIDs = [UUID()]
        var deleted = WeeklyWorkoutPlan.Entry(dayKey: today, routine: .walk5)
        deleted.isDeleted = true
        let previous = WeeklyWorkoutPlan.Entry(dayKey: yesterday, routine: .lowerBody30)
        [pending, completed, deleted, previous,
         .init(dayKey: WeeklyWorkoutPlan.dayKey(day(-2), calendar: calendar), isRestDay: true)]
            .forEach { plan.put($0) }

        #expect(plan.pendingWorkouts(on: day(0), calendar: calendar).map(\.id) == [pending.id])
        #expect(plan.pendingWorkouts(on: day(-1), calendar: calendar).map(\.id) == [previous.id])
        #expect(plan.pendingWorkouts(on: day(-2), calendar: calendar).isEmpty)
    }
}
