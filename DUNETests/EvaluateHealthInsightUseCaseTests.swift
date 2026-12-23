import Foundation
import Testing
@testable import DUNE

@Suite("EvaluateHealthInsightUseCase")
struct EvaluateHealthInsightUseCaseTests {
    @Test("Step achievement captures actual total and rejects invalid samples")
    func stepSnapshot() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let result = EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: 12_345, now: now)
        #expect(result?.celebration?.metrics.first?.value == 12_345)
        #expect(result?.celebration?.metrics.first?.reference == 10_000)
        #expect(result?.celebration?.occurredAt == now)
        #expect(EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: .infinity) == nil)
        #expect(EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: .nan) == nil)
        #expect(EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: 200_001) == nil)
    }

    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()
    private let referenceDate = Date(timeIntervalSince1970: 1_741_564_800)

    private func makeSleepDebtAnalysis(
        weeklyDeficitMinutes: Double = 210,
        level: SleepDeficitAnalysis.DeficitLevel = .mild,
        todayDeficitMinutes: Double = 30,
        todayOffsetDays: Int = 0,
        referenceDate: Date? = nil
    ) -> SleepDeficitAnalysis {
        let today = calendar.startOfDay(for: referenceDate ?? self.referenceDate)
        let applicableDate = calendar.date(byAdding: .day, value: todayOffsetDays, to: today) ?? today
        let previousDate = calendar.date(byAdding: .day, value: -1, to: applicableDate) ?? applicableDate

        return SleepDeficitAnalysis(
            shortTermAverage: 480,
            longTermAverage: 470,
            weeklyDeficit: weeklyDeficitMinutes,
            dailyDeficits: [
                .init(date: previousDate, actualMinutes: 420, deficitMinutes: 60),
                .init(date: applicableDate, actualMinutes: 450, deficitMinutes: todayDeficitMinutes)
            ],
            level: level,
            dataPointCount: 14
        )
    }

    // MARK: - RHR Anomaly

    @Test("RHR: detects significant increase")
    func rhrSignificantIncrease() {
        let baseline = Array(repeating: 60.0, count: 7)
        let result = EvaluateHealthInsightUseCase.evaluateRHR(
            todayValue: 72, // 20% higher, above 15% threshold
            recentDailyAverages: baseline
        )
        #expect(result != nil)
        #expect(result?.type == .rhrAnomaly)
        #expect(result?.severity == .attention)
    }

    @Test("RHR: returns nil when within normal range")
    func rhrWithinNormalRange() {
        let baseline = Array(repeating: 60.0, count: 7)
        let result = EvaluateHealthInsightUseCase.evaluateRHR(
            todayValue: 63, // 5% higher — below 15% threshold
            recentDailyAverages: baseline
        )
        #expect(result == nil)
    }

    @Test("RHR: returns nil for baseline too short")
    func rhrBaselineTooShort() {
        let result = EvaluateHealthInsightUseCase.evaluateRHR(
            todayValue: 72,
            recentDailyAverages: [60, 62, 58]
        )
        #expect(result == nil)
    }

    // MARK: - Sleep Complete

    @Test("Sleep: creates insight for valid sleep")
    func sleepValid() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepComplete(totalMinutes: 480)
        #expect(result != nil)
        #expect(result?.type == .sleepComplete)
        #expect(result?.severity == .informational)
    }

    @Test("Sleep: returns nil for zero minutes")
    func sleepZero() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepComplete(totalMinutes: 0)
        #expect(result == nil)
    }

    @Test("Sleep: returns nil for negative minutes")
    func sleepNegative() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepComplete(totalMinutes: -30)
        #expect(result == nil)
    }



    @Test("SleepDebt: creates attention insight when debt is present")
    func sleepDebtDetected() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepDebt(
            analysis: makeSleepDebtAnalysis(),
            now: referenceDate,
            calendar: calendar
        )
        #expect(result != nil)
        #expect(result?.type == .sleepDebt)
        #expect(result?.severity == .attention)
        #expect(result?.date == referenceDate)
    }

    @Test("SleepDebt: returns nil for good level")
    func sleepDebtGoodLevel() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepDebt(
            analysis: makeSleepDebtAnalysis(
                weeklyDeficitMinutes: 90,
                level: .good
            ),
            now: referenceDate,
            calendar: calendar
        )
        #expect(result == nil)
    }

    @Test("SleepDebt: returns nil when today's deficit is zero")
    func sleepDebtTodayDeficitZero() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepDebt(
            analysis: makeSleepDebtAnalysis(todayDeficitMinutes: 0),
            now: referenceDate,
            calendar: calendar
        )
        #expect(result == nil)
    }

    @Test("SleepDebt: returns nil when deficit applies to a prior day")
    func sleepDebtPriorDayOnly() {
        let result = EvaluateHealthInsightUseCase.evaluateSleepDebt(
            analysis: makeSleepDebtAnalysis(todayOffsetDays: -1),
            now: referenceDate,
            calendar: calendar
        )
        #expect(result == nil)
    }

    // MARK: - Step Goal

    @Test("Steps: triggers at goal threshold")
    func stepsAtGoal() {
        let result = EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: 10_000)
        #expect(result != nil)
        #expect(result?.type == .stepGoal)
        #expect(result?.severity == .celebration)
    }

    @Test("Steps: triggers above goal")
    func stepsAboveGoal() {
        let result = EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: 15_000)
        #expect(result != nil)
    }

    @Test("Steps: returns nil below goal")
    func stepsBelowGoal() {
        let result = EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: 9_999)
        #expect(result == nil)
    }

    // MARK: - Weight Update

    @Test("Weight: creates insight with delta")
    func weightWithDelta() {
        let result = EvaluateHealthInsightUseCase.evaluateWeight(
            newValue: 75.0,
            previousValue: 76.0
        )
        #expect(result != nil)
        #expect(result?.type == .weightUpdate)
        #expect(result?.severity == .informational)
    }

    @Test("Weight: creates insight without previous value")
    func weightNoPrevious() {
        let result = EvaluateHealthInsightUseCase.evaluateWeight(
            newValue: 75.0,
            previousValue: nil
        )
        #expect(result != nil)
    }

    @Test("Weight: returns nil for out-of-range value")
    func weightOutOfRange() {
        let result = EvaluateHealthInsightUseCase.evaluateWeight(
            newValue: 600,
            previousValue: nil
        )
        #expect(result == nil)
    }

    @Test("Weight: returns nil for zero")
    func weightZero() {
        let result = EvaluateHealthInsightUseCase.evaluateWeight(
            newValue: 0,
            previousValue: nil
        )
        #expect(result == nil)
    }

    // MARK: - Body Fat Update

    @Test("BodyFat: creates insight for valid value")
    func bodyFatValid() {
        let result = EvaluateHealthInsightUseCase.evaluateBodyFat(newValue: 18.5)
        #expect(result != nil)
        #expect(result?.type == .bodyFatUpdate)
    }

    @Test("BodyFat: returns nil for zero")
    func bodyFatZero() {
        let result = EvaluateHealthInsightUseCase.evaluateBodyFat(newValue: 0)
        #expect(result == nil)
    }

    @Test("BodyFat: returns nil for over 100")
    func bodyFatOver100() {
        let result = EvaluateHealthInsightUseCase.evaluateBodyFat(newValue: 101)
        #expect(result == nil)
    }

    // MARK: - BMI Update

    @Test("BMI: creates insight for valid value")
    func bmiValid() {
        let result = EvaluateHealthInsightUseCase.evaluateBMI(newValue: 22.5)
        #expect(result != nil)
        #expect(result?.type == .bmiUpdate)
    }

    @Test("BMI: returns nil for zero")
    func bmiZero() {
        let result = EvaluateHealthInsightUseCase.evaluateBMI(newValue: 0)
        #expect(result == nil)
    }

    // MARK: - Workout PR

    @Test("WorkoutPR: creates insight for PR")
    func workoutPRValid() {
        let result = EvaluateHealthInsightUseCase.evaluateWorkoutPR(
            activityName: "Running",
            recordTypeNames: ["Fastest Pace", "Longest Distance"]
        )
        #expect(result != nil)
        #expect(result?.type == .workoutPR)
        #expect(result?.severity == .celebration)
    }

    @Test("WorkoutPR: returns nil for empty record types")
    func workoutPREmpty() {
        let result = EvaluateHealthInsightUseCase.evaluateWorkoutPR(
            activityName: "Running",
            recordTypeNames: []
        )
        #expect(result == nil)
    }

    @Test("WorkoutReward: creates insight from representative reward event")
    func workoutRewardRepresentativeEvent() {
        let event = WorkoutRewardEvent(
            id: "reward-1",
            workoutID: "workout-1",
            activityTypeRawValue: WorkoutActivityType.running.rawValue,
            date: Date(),
            kind: .badgeUnlocked,
            title: "New Badge Unlocked",
            detail: "10K",
            pointsAwarded: 0,
            levelAfterEvent: nil
        )

        let award = WorkoutBadgeAward(
            activityType: .running,
            kind: .milestone(.init(metric: .distanceMeters, tier: 2, threshold: 10_000, achievedValue: 10_010))
        )
        let result = EvaluateHealthInsightUseCase.evaluateWorkoutReward(
            activityName: "Running",
            representativeEvent: event,
            unlockedBadges: [award]
        )

        #expect(result != nil)
        #expect(result?.type == .workoutPR)
        #expect(result?.route?.destination == .activityPersonalRecords)
        #expect(result?.route?.badgeAwards == [award])
        #expect(result?.severity == .celebration)
        #expect([
            String(localized: "New Badge Unlocked"),
            String(localized: "🏅 A new badge in your collection")
        ].contains(result?.title ?? ""))
        #expect(result?.body == String(localized: "Running: 10K"))
    }

    @Test("WorkoutReward: falls back to activity name when detail is empty")
    func workoutRewardEmptyDetailUsesActivityName() {
        let event = WorkoutRewardEvent(
            id: "reward-2",
            workoutID: "workout-2",
            activityTypeRawValue: WorkoutActivityType.running.rawValue,
            date: Date(),
            kind: .badgeUnlocked,
            title: "New Badge Unlocked",
            detail: "",
            pointsAwarded: 0,
            levelAfterEvent: nil
        )

        let result = EvaluateHealthInsightUseCase.evaluateWorkoutReward(
            activityName: "Running",
            representativeEvent: event
        )

        #expect(result?.body == "Running")
    }

    @Test("RHR variations retain the measured value and prior average")
    func rhrCopyRotation() throws {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: referenceDate)!
        for current in [48.0, 72.0] {
            var titles = Set<String>()
            for date in [referenceDate, tomorrow] {
                let first = try #require(EvaluateHealthInsightUseCase.evaluateRHR(
                    todayValue: current, recentDailyAverages: Array(repeating: 60, count: 7), now: date
                ))
                let retry = try #require(EvaluateHealthInsightUseCase.evaluateRHR(
                    todayValue: current, recentDailyAverages: Array(repeating: 60, count: 7), now: date
                ))
                #expect(first.title == retry.title)
                #expect(first.body == retry.body)
                #expect(first.body.contains(String(Int(current))))
                #expect(first.body.contains("60"))
                #expect(first.body.contains((current > 60 ? String(localized: "higher than usual") : String(localized: "lower than usual"))))
                titles.insert(first.title)
            }
            #expect(titles.count == 2)
        }
    }

    @Test("Nightly HRV copy retains actual measurement across days")
    func nightlyHRVCopyRotation() {
        let nextDate = calendar.date(byAdding: .day, value: 1, to: referenceDate)!
        let first = EvaluateHealthInsightUseCase.nightlyHRVAlert(value: 36, date: referenceDate)
        let second = EvaluateHealthInsightUseCase.nightlyHRVAlert(value: 36, date: nextDate)
        #expect(first.title != second.title)
        #expect(first.body.contains("36 ms"))
        #expect(second.body.contains("36 ms"))
    }

    @Test("Previous nightly sleep comparison requires a valid measurement")
    func sleepComparisonCopy() throws {
        let longer = try #require(EvaluateHealthInsightUseCase.evaluateSleepComplete(
            totalMinutes: 480, previousNightMinutes: 420, now: referenceDate
        ))
        let shorter = try #require(EvaluateHealthInsightUseCase.evaluateSleepComplete(
            totalMinutes: 480, previousNightMinutes: 540, now: referenceDate
        ))
        let missing = try #require(EvaluateHealthInsightUseCase.evaluateSleepComplete(
            totalMinutes: 480, previousNightMinutes: nil, now: referenceDate
        ))
        let invalid = try #require(EvaluateHealthInsightUseCase.evaluateSleepComplete(
            totalMinutes: 480, previousNightMinutes: .infinity, now: referenceDate
        ))
        #expect(longer.body != shorter.body)
        #expect(missing.body == invalid.body)
        #expect(longer.body != missing.body)
        #expect(shorter.body != missing.body)
    }

    @Test("Workout PR uses validated previous and new metric values, preserving the snapshot and route")
    func workoutRecordMeasuredCopy() throws {
        let event = WorkoutRewardEvent(
            id: "pr-workout-1-longestDistance", workoutID: "workout-1",
            activityTypeRawValue: WorkoutActivityType.running.rawValue,
            date: referenceDate, kind: .personalRecord, title: "Personal Record",
            detail: "Longest distance", pointsAwarded: 60, levelAfterEvent: nil
        )
        let snapshot = CelebrationSnapshot(
            id: event.id, occurredAt: referenceDate, kind: .personalRecord,
            title: event.title, workoutID: event.workoutID,
            metrics: [.init(label: "Distance", value: 10.4, unit: .kilometers, reference: 9.8, referenceKind: .previous)]
        )
        let result = try #require(EvaluateHealthInsightUseCase.evaluateWorkoutReward(
            activityName: "Running", representativeEvent: event, celebration: snapshot
        ))
        #expect(result.body.contains("Running"))
        #expect(result.body.contains(10.4.formatted(.number.precision(.fractionLength(0...1)))))
        #expect(result.body.contains(9.8.formatted(.number.precision(.fractionLength(0...1)))))
        #expect(result.route == .workoutDetail(workoutID: event.workoutID))
        #expect(result.celebration == snapshot)
    }

}
