import Foundation
import Testing
@testable import DUNE

struct DailyWorkoutLoadServiceTests {
    private typealias Load = DailyWorkoutLoadService

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private var today: Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!
    }

    private func workout(
        _ day: Int = 0,
        duration: Double? = 1200,
        zones: [Double]? = nil,
        bpm: Double? = nil,
        effort: Double? = 5
    ) -> Load.Workout {
        Load.Workout(
            id: "workout-\(day)", name: "Workout",
            startedAt: calendar.date(byAdding: .day, value: day, to: today)!,
            duration: duration, zoneSeconds: zones, averageHeartRate: bpm, effort: effort
        )
    }

    private var recovery: Load.Recovery {
        .init(score: 60, evaluatedAt: today, sleepMinutes: 430, sleepDate: today.addingTimeInterval(-3600))
    }

    @Test
    func contributionPrefersStoredZonesThenAverageHeartRateThenRecordedEffort() {
        let measured = Load.contribution(workout(zones: [600, 0, 0, 0, 600], bpm: 170))
        #expect(measured.source == .recordedZones)
        #expect(measured.load == 12)

        let sparse = Load.contribution(workout(zones: [0, 0, 0, 0, 50], bpm: 155))
        #expect(sparse.source == .averageHeartRate)
        #expect(sparse.load == 16)

        let selfReported = Load.contribution(workout(bpm: .infinity, effort: 7))
        #expect(selfReported.source == .recordedEffort)
        #expect(selfReported.load == 14)
        #expect(Load.contribution(workout(duration: 0)).source == .missingDuration)
        #expect(Load.contribution(workout(zones: [0, .nan, 0, 0, 0], effort: nil)).load == nil)
    }

    @Test
    func preservesEmptyUnknownMissingIntensityAndPartialStates() {
        func total(_ workouts: [Load.Workout], _ visibility: Load.Visibility) -> Load.Total {
            Load.estimate(workouts: workouts, visibility: visibility, recovery: nil, reference: today, calendar: calendar).total
        }

        #expect(total([], .observed) == .noWorkouts)
        #expect(total([], .unconfirmed) == .unobserved)
        #expect(total([], .failed) == .unobserved)
        #expect(total([workout(effort: nil)], .observed) == .missingIntensity)
        #expect(total([workout(), workout(effort: nil)], .observed) == .partial(10))
        #expect(total([workout()], .failed) == .partial(10))
        #expect(total([workout()], .observed) == .complete(10))
    }

    @Test
    func countsOnlyCompletePriorWorkoutDaysAndKeepsTodayOutOfTheRange() {
        let history = (1...6).map { workout(-$0, duration: Double($0 + 1) * 120) }
        let day28 = workout(-28, duration: 960)
        let todayWorkout = workout(duration: 6000)
        let result = Load.estimate(
            workouts: history + [day28, workout(-29), todayWorkout, workout(1)],
            visibility: .observed, recovery: recovery, reference: today, calendar: calendar
        )

        #expect(result.baselineDays == 7)
        #expect(result.baselineMedian == 5)
        #expect(result.total == .complete(50))
        let range = result.range
        #expect(range?.lowerBound == 4)
        #expect(abs((range?.upperBound ?? 0) - 5.2) < 0.0001)
        #expect(Load.historyStart(reference: today, calendar: calendar) ==
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 5)))

        let incompleteDay = Load.estimate(
            workouts: history + [day28, workout(-28, effort: nil)],
            visibility: .observed, recovery: recovery, reference: today, calendar: calendar
        )
        #expect(incompleteDay.baselineDays == 6)
        #expect(incompleteDay.range == nil)
    }

    @Test
    func requiresCurrentRecoveryEvenWithEnoughHistory() {
        let history = (1...7).map { workout(-$0) }
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let stale = Load.Recovery(score: 85, evaluatedAt: today, sleepMinutes: 480, sleepDate: yesterday)
        let result = Load.estimate(
            workouts: history, visibility: .observed, recovery: stale, reference: today, calendar: calendar
        )
        #expect(result.baselineMedian == 10)
        #expect(result.recovery == nil)
        #expect(result.range == nil)
    }
}

extension DailyWorkoutLoadServiceTests {
    @Test
    func usesStartDayForCrossMidnightSessionsAndWaitsForAnEnd() {
        let start = calendar.startOfDay(for: today)
        let crossMidnight = Load.Workout(
            id: "midnight", name: "Running", startedAt: start.addingTimeInterval(-600),
            duration: 1200, effort: 5, endedAt: start.addingTimeInterval(600)
        )
        let inProgress = Load.Workout(
            id: "in-progress", name: "Walking", startedAt: today.addingTimeInterval(-60),
            duration: 300, effort: 5, endedAt: today.addingTimeInterval(240)
        )
        let result = Load.estimate(
            workouts: [crossMidnight, inProgress], visibility: .observed,
            recovery: nil, reference: today, calendar: calendar
        )
        #expect(result.total == .noWorkouts)
        #expect(result.baselineDays == 1)
        #expect(result.contributions.isEmpty)
    }
}
