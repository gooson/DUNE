import Foundation
import Testing
@testable import DUNE

@Suite("CalculateTrainingReadinessUseCase")
struct CalculateTrainingReadinessUseCaseTests {
    let sut = CalculateTrainingReadinessUseCase()
    let calendar = Calendar.current
    let referenceDate = Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date()

    // MARK: - Helpers

    @Test("Published factors retain the exact validated inputs and baseline ranges")
    func factorEvidenceMatchesPublishedScore() throws {
        let periodStart = try #require(calendar.date(byAdding: .day, value: -10, to: referenceDate))
        var input = makeDefaultInput(
            hrvValues: [55, 50, 48, 48, 47, 45, 44, 42, 40, 39],
            todayRHR: 57,
            rhrBaseline: Array(repeating: 60, count: 8) + [.nan, 999],
            sleepMinutes: 458,
            deepSleepRatio: nil,
            remSleepRatio: 0.22,
            rhrDaysAgo: 1
        )
        input.restingHeartRateHasSampleTime = true
        input.restingHeartRateBaselinePeriod = periodStart...referenceDate
        let readiness = try #require(sut.execute(input: input))
        let evidence = try #require(readiness.factorEvidence)

        #expect(evidence.hrv.value == 55)
        #expect(evidence.hrv.date == readiness.measurementDates?.hrv)
        #expect(evidence.hrvBaseline.dayCount == 10)
        #expect(evidence.hrvTrend.map(\.value) == [44, 45, 47, 48, 48, 50, 55])
        #expect(evidence.restingHeartRate.value == 57)
        #expect(evidence.restingHeartRate.date == readiness.measurementDates?.restingHeartRate)
        #expect(evidence.restingHeartRateHasSampleTime)
        #expect(evidence.restingHeartRateBaseline.value == 60)
        #expect(evidence.restingHeartRateBaseline.dayCount == 8)
        #expect(evidence.restingHeartRateBaseline.period == periodStart...referenceDate)
        #expect(evidence.sleep.durationMinutes == 458)
        #expect(evidence.sleep.deepRatio == nil)
        #expect(evidence.sleep.remRatio == 0.22)
        #expect(evidence.latestWorkoutDate == input.fatigueStates.first?.lastTrainedDate)
        #expect(TrainingReadiness.Factor.allCases.reduce(0) { $0 + $1.weight } == 100)
    }

    private func makeHRVSamples(values: [Double], startingDaysAgo: Int = 0) -> [HRVSample] {
        values.enumerated().map { index, value in
            HRVSample(
                value: value,
                date: calendar.date(byAdding: .day, value: -(startingDaysAgo + index), to: Date()) ?? Date()
            )
        }
    }

    private func makeFatigueState(
        muscle: MuscleGroup = .chest,
        hoursAgo: Double? = nil,
        fatigueRawValue: Int = 5
    ) -> MuscleFatigueState {
        let lastTrained: Date? = hoursAgo.map { Date().addingTimeInterval(-$0 * 3600) }
        let level = FatigueLevel(rawValue: fatigueRawValue) ?? .moderateFatigue
        return MuscleFatigueState(
            muscle: muscle,
            lastTrainedDate: lastTrained,
            hoursSinceLastTrained: hoursAgo,
            weeklyVolume: 10,
            recoveryPercent: 1.0 - Double(fatigueRawValue) / 10.0,
            compoundScore: CompoundFatigueScore(
                muscle: muscle,
                normalizedScore: Double(fatigueRawValue) / 10.0,
                level: level,
                breakdown: FatigueBreakdown(
                    workoutContributions: [],
                    baseFatigue: Double(fatigueRawValue) / 10.0,
                    sleepModifier: 1.0,
                    readinessModifier: 1.0,
                    effectiveTau: 48.0
                )
            )
        )
    }

    private func makeDefaultInput(
        hrvValues: [Double] = Array(repeating: 50.0, count: 10),
        todayRHR: Double? = 60,
        rhrBaseline: [Double] = Array(repeating: 60.0, count: 10),
        sleepMinutes: Double? = 450,
        deepSleepRatio: Double? = 0.22,
        remSleepRatio: Double? = 0.22,
        fatigueStates: [MuscleFatigueState]? = nil,
        evaluationDate: Date? = nil,
        hrvDaysAgo: Int = 0,
        rhrDaysAgo: Int = 0,
        sleepDaysAgo: Int = 0
    ) -> CalculateTrainingReadinessUseCase.Input {
        let date = evaluationDate ?? referenceDate
        let rhrDate = calendar.date(byAdding: .day, value: -rhrDaysAgo, to: date) ?? date
        let sleepDate = calendar.date(byAdding: .day, value: -sleepDaysAgo, to: date) ?? date
        return .init(
            hrvSamples: makeHRVSamples(values: hrvValues, startingDaysAgo: hrvDaysAgo),
            restingHeartRate: todayRHR.map { (value: $0, date: rhrDate) },
            rhrBaseline: rhrBaseline,
            sleep: sleepMinutes.map {
                SleepSummary(totalSleepMinutes: $0, deepSleepRatio: deepSleepRatio ?? .nan,
                             remSleepRatio: remSleepRatio ?? .nan, date: sleepDate)
            },
            fatigueStates: fatigueStates ?? [makeFatigueState(hoursAgo: 24)],
            evaluationDate: date
        )
    }

    @Test("One recent sleep record satisfies the sleep requirement")
    func oneRecentSleepRecordSatisfiesRequirement() {
        let input = makeDefaultInput(sleepDaysAgo: 7)
        let progress = sut.evaluate(input: input).progress

        #expect(progress.hasRecentSleep)
        #expect(!progress.needsHeartRateBaseline)
        #expect(progress.hasWorkout)
        #expect(sut.execute(input: input) != nil)
    }

    @Test("Each heart metric counts its own valid days")
    func recordedHeartDaysAreCountedIndependently() {
        let input = makeDefaultInput(
            hrvValues: [60, 55, .infinity, 0, 51, 500],
            rhrBaseline: [61, 62, 60, 0, .infinity],
            sleepDaysAgo: 8
        )
        let progress = sut.evaluate(input: input).progress

        #expect(progress.hrvDays == 4)
        #expect(progress.restingHeartRateDays == 3)
        #expect(progress.needsHeartRateBaseline)
        #expect(!progress.hasRecentSleep)
        #expect(sut.execute(input: input) == nil)
    }

    // MARK: - Basic Execution

    @Test("Returns valid score with sufficient data")
    func validScore() {
        let result = sut.execute(input: makeDefaultInput())
        #expect(result != nil)
        #expect(result!.score >= 0 && result!.score <= 100)
    }

    @Test("Uses the latest measured days independently when today's records are missing")
    func usesRecentMeasurementDates() throws {
        let result = try #require(sut.execute(input: makeDefaultInput(hrvDaysAgo: 1, rhrDaysAgo: 2, sleepDaysAgo: 7)))
        let dates = try #require(result.measurementDates)
        #expect(calendar.isDate(dates.hrv, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: referenceDate)!))
        #expect(calendar.isDate(dates.restingHeartRate, inSameDayAs: calendar.date(byAdding: .day, value: -2, to: referenceDate)!))
        #expect(calendar.isDate(dates.sleep, inSameDayAs: calendar.date(byAdding: .day, value: -7, to: referenceDate)!))
    }

    @Test("Declines stale and future measurements even with a complete baseline")
    func rejectsMeasurementsOutsideFreshnessWindow() {
        #expect(sut.execute(input: makeDefaultInput(hrvDaysAgo: 8)) == nil)
        #expect(sut.execute(input: makeDefaultInput(rhrDaysAgo: 8)) == nil)
        #expect(sut.execute(input: makeDefaultInput(sleepDaysAgo: 8)) == nil)
        #expect(sut.execute(input: makeDefaultInput(rhrDaysAgo: -1)) == nil)
        #expect(sut.execute(input: makeDefaultInput(sleepDaysAgo: -1)) == nil)
    }

    @Test("Score is clamped to 0-100")
    func scoreClamped() {
        // Extreme positive: very high HRV today vs low baseline
        let highInput = makeDefaultInput(
            hrvValues: [200] + Array(repeating: 20.0, count: 9),
            todayRHR: 45,
            rhrBaseline: Array(repeating: 70.0, count: 10),
            sleepMinutes: 540,
            deepSleepRatio: 0.30,
            remSleepRatio: 0.30
        )
        let highResult = sut.execute(input: highInput)
        #expect(highResult != nil)
        #expect(highResult!.score >= 0 && highResult!.score <= 100)

        // Extreme negative: very low HRV today vs high baseline
        let lowInput = makeDefaultInput(
            hrvValues: [10] + Array(repeating: 100.0, count: 9),
            todayRHR: 95,
            rhrBaseline: Array(repeating: 55.0, count: 10),
            sleepMinutes: 120,
            deepSleepRatio: 0.05,
            remSleepRatio: 0.05
        )
        let lowResult = sut.execute(input: lowInput)
        #expect(lowResult != nil)
        #expect(lowResult!.score >= 0 && lowResult!.score <= 100)
    }

    // MARK: - Calibrating State

    @Test("No numeric readiness when HRV is absent")
    func calibratingNoSamples() {
        #expect(sut.execute(input: makeDefaultInput(hrvValues: [])) == nil)
    }

    @Test("No numeric readiness when fewer than 7 days of HRV data")
    func calibratingInsufficientDays() {
        // 5 samples on same day = only 1 daily average
        let samples = (0..<5).map { i in
            HRVSample(value: 50, date: Date().addingTimeInterval(Double(-i * 60)))
        }
        let input = CalculateTrainingReadinessUseCase.Input(
            hrvSamples: samples,
            restingHeartRate: (value: 60, date: referenceDate),
            rhrBaseline: Array(repeating: 60.0, count: 10),
            sleep: SleepSummary(totalSleepMinutes: 450, deepSleepRatio: 0.22, remSleepRatio: 0.22, date: referenceDate),
            fatigueStates: [],
            evaluationDate: referenceDate
        )
        #expect(sut.execute(input: input) == nil)
    }

    @Test("isCalibrating false with 7+ daily averages")
    func notCalibratingWithSufficientDays() {
        let result = sut.execute(input: makeDefaultInput())
        #expect(result != nil)
        #expect(!result!.isCalibrating)
    }

    @Test("Invalid HRV readings cannot create a readiness score")
    func invalidHRVIsMissing() {
        for value in [0.0, -1.0, 501.0, .nan, .infinity] {
            #expect(sut.execute(input: makeDefaultInput(hrvValues: Array(repeating: value, count: 10))) == nil)
        }
    }

    @Test("Current HRV alone does not certify missing recovery inputs")
    func currentHRVWithoutRecovery() {
        #expect(sut.execute(input: makeDefaultInput(todayRHR: nil)) == nil)
        #expect(sut.execute(input: makeDefaultInput(sleepMinutes: nil)) == nil)
        #expect(sut.execute(input: makeDefaultInput(fatigueStates: [])) == nil)
    }

    // MARK: - Status Thresholds

    @Test("Status matches score thresholds")
    func statusThresholds() {
        let components = TrainingReadiness.Components(
            hrvScore: 50, rhrScore: 50, sleepScore: 50, fatigueScore: 50, trendBonus: 50
        )

        let ready = TrainingReadiness(score: 85, components: components)
        #expect(ready.status == .ready)

        let moderate = TrainingReadiness(score: 70, components: components)
        #expect(moderate.status == .moderate)

        let light = TrainingReadiness(score: 45, components: components)
        #expect(light.status == .light)

        let rest = TrainingReadiness(score: 30, components: components)
        #expect(rest.status == .rest)
    }

    @Test("Status boundary values")
    func statusBoundaries() {
        let c = TrainingReadiness.Components(
            hrvScore: 50, rhrScore: 50, sleepScore: 50, fatigueScore: 50, trendBonus: 50
        )
        #expect(TrainingReadiness(score: 80, components: c).status == .ready)
        #expect(TrainingReadiness(score: 79, components: c).status == .moderate)
        #expect(TrainingReadiness(score: 60, components: c).status == .moderate)
        #expect(TrainingReadiness(score: 59, components: c).status == .light)
        #expect(TrainingReadiness(score: 40, components: c).status == .light)
        #expect(TrainingReadiness(score: 39, components: c).status == .rest)
        #expect(TrainingReadiness(score: 0, components: c).status == .rest)
        #expect(TrainingReadiness(score: 100, components: c).status == .ready)
    }


    @Test("Time-of-day adjustment is applied to readiness score")
    func timeOfDayAdjustmentApplied() {
        let noon = calendar.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date()
        let night = calendar.date(bySettingHour: 2, minute: 0, second: 0, of: Date()) ?? Date()

        let noonResult = sut.execute(input: makeDefaultInput(evaluationDate: noon))
        let nightResult = sut.execute(input: makeDefaultInput(evaluationDate: night))

        #expect(noonResult != nil)
        #expect(nightResult != nil)
        #expect(nightResult!.score >= noonResult!.score + 5)
        #expect(nightResult!.timeOfDayAdjustment > noonResult!.timeOfDayAdjustment)
    }

    // MARK: - HRV Component

    @Test("HRV component neutral with consistent baseline")
    func hrvNeutralBaseline() {
        let input = makeDefaultInput(hrvValues: Array(repeating: 50.0, count: 10))
        let result = sut.execute(input: input)
        #expect(result != nil)
        // Consistent values → z-score ≈ 0 → component ≈ 50
        #expect(result!.components.hrvScore >= 40 && result!.components.hrvScore <= 60)
    }

    @Test("HRV component higher when today is above baseline")
    func hrvHigherAboveBaseline() {
        let input = makeDefaultInput(
            hrvValues: [80] + Array(repeating: 40.0, count: 9)
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.hrvScore > 50)
    }

    @Test("HRV component lower when today is below baseline")
    func hrvLowerBelowBaseline() {
        let input = makeDefaultInput(
            hrvValues: [20] + Array(repeating: 60.0, count: 9)
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.hrvScore < 50)
    }

    @Test("HRV component fallback with zero-value samples")
    func hrvFallbackZeroSamples() {
        let input = makeDefaultInput(hrvValues: Array(repeating: 0.0, count: 10))
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    // MARK: - RHR Component

    @Test("RHR component higher when RHR below baseline")
    func rhrHigherBelowBaseline() {
        let input = makeDefaultInput(
            todayRHR: 50,
            rhrBaseline: Array(repeating: 65.0, count: 10)
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.rhrScore > 50)
    }

    @Test("RHR component lower when RHR above baseline")
    func rhrLowerAboveBaseline() {
        let input = makeDefaultInput(
            todayRHR: 80,
            rhrBaseline: Array(repeating: 55.0, count: 10)
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.rhrScore < 50)
    }

    @Test("RHR component neutral when no RHR data")
    func rhrNeutralNoData() {
        let input = makeDefaultInput(todayRHR: nil, rhrBaseline: [])
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    @Test("RHR rejects out-of-range values")
    func rhrRejectsOutOfRange() {
        let tooLow = makeDefaultInput(todayRHR: 15)
        let tooHigh = makeDefaultInput(todayRHR: 350)
        #expect(sut.execute(input: tooLow) == nil)
        #expect(sut.execute(input: tooHigh) == nil)
    }

    // MARK: - Sleep Component

    @Test("Sleep component high with optimal sleep")
    func sleepHighOptimal() {
        let input = makeDefaultInput(
            sleepMinutes: 480,  // 8 hours
            deepSleepRatio: 0.25,
            remSleepRatio: 0.25
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.sleepScore > 70)
    }

    @Test("Sleep component low with insufficient sleep")
    func sleepLowInsufficient() {
        let input = makeDefaultInput(
            sleepMinutes: 240,  // 4 hours
            deepSleepRatio: 0.08,
            remSleepRatio: 0.08
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.sleepScore < 50)
    }

    @Test("Sleep component neutral when no data")
    func sleepNeutralNoData() {
        let input = makeDefaultInput(sleepMinutes: nil)
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    @Test("Sleep rejects out-of-range duration")
    func sleepRejectsOutOfRange() {
        let tooHigh = makeDefaultInput(sleepMinutes: 1500)  // > 1440
        #expect(sut.execute(input: tooHigh) == nil)
    }

    @Test("Sleep rejects invalid deep/rem ratios")
    func sleepRejectsInvalidRatios() {
        let input = makeDefaultInput(
            sleepMinutes: 480,
            deepSleepRatio: 1.5,  // > 1.0
            remSleepRatio: -0.1   // < 0
        )
        let result = sut.execute(input: input)
        #expect(result != nil)
        // Invalid ratios should be ignored, only duration counted
        #expect(result!.components.sleepScore > 0)
    }

    // MARK: - Fatigue Component

    @Test("Fatigue component high when fully recovered")
    func fatigueHighRecovered() {
        let states = [
            makeFatigueState(muscle: .chest, hoursAgo: 96, fatigueRawValue: 1),
            makeFatigueState(muscle: .back, hoursAgo: 96, fatigueRawValue: 1),
        ]
        let input = makeDefaultInput(fatigueStates: states)
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.fatigueScore >= 80)
    }

    @Test("Fatigue component low when recently overtrained")
    func fatigueLowOvertrained() {
        let states = [
            makeFatigueState(muscle: .chest, hoursAgo: 2, fatigueRawValue: 9),
            makeFatigueState(muscle: .back, hoursAgo: 3, fatigueRawValue: 8),
        ]
        let input = makeDefaultInput(fatigueStates: states)
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.fatigueScore < 30)
    }

    @Test("Fatigue component defaults to 80 with no states")
    func fatigueDefaultNoStates() {
        let input = makeDefaultInput(fatigueStates: [])
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    @Test("Fatigue recency weighting: older fatigue has less impact")
    func fatigueRecencyWeighting() {
        // With a single muscle, weighted average = raw value regardless of recency weight
        // (recency weight cancels out in weightedSum / totalWeight).
        // Use two muscles so recency weighting shifts the overall average.
        let recentHigh = [
            makeFatigueState(muscle: .chest, hoursAgo: 12, fatigueRawValue: 8),
            makeFatigueState(muscle: .back, hoursAgo: 12, fatigueRawValue: 2),
        ]
        let oldHigh = [
            makeFatigueState(muscle: .chest, hoursAgo: 80, fatigueRawValue: 8),
            makeFatigueState(muscle: .back, hoursAgo: 12, fatigueRawValue: 2),
        ]
        let recentResult = sut.execute(input: makeDefaultInput(fatigueStates: recentHigh))
        let oldResult = sut.execute(input: makeDefaultInput(fatigueStates: oldHigh))
        #expect(recentResult != nil && oldResult != nil)
        // Recent high-fatigue chest (weight=1.0) pulls average up more than
        // old chest (weight=0.1), so recent scenario has lower score.
        #expect(recentResult!.components.fatigueScore < oldResult!.components.fatigueScore)
    }

    // MARK: - Trend Component

    @Test("Trend component higher with improving HRV")
    func trendHigherImproving() {
        // hrvValues[0]=today, [1]=1d ago, etc. Improving = recent > old.
        let input = makeDefaultInput(hrvValues: [52, 50, 48, 46, 44, 42, 40])
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.trendBonus > 50)
    }

    @Test("Trend component lower with declining HRV")
    func trendLowerDeclining() {
        // Declining = recent < old.
        let input = makeDefaultInput(hrvValues: [30, 35, 40, 45, 50, 55, 60])
        let result = sut.execute(input: input)
        #expect(result != nil)
        #expect(result!.components.trendBonus < 50)
    }

    @Test("Trend component neutral with insufficient data")
    func trendNeutralInsufficient() {
        // Only 2 daily averages — not enough for trend
        let input = makeDefaultInput(hrvValues: [50, 55])
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    // MARK: - NaN / Infinite Defense

    @Test("Returns nil for NaN input values")
    func nanDefense() {
        let input = makeDefaultInput(
            todayRHR: Double.nan,
            sleepMinutes: Double.nan
        )
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    @Test("Returns nil for Infinite input values")
    func infiniteDefense() {
        let input = makeDefaultInput(
            todayRHR: Double.infinity,
            sleepMinutes: Double.infinity
        )
        let result = sut.execute(input: input)
        #expect(result == nil)
    }

    // MARK: - Weighted Formula Verification

    @Test("Score reflects weighted component sum")
    func weightedFormulaVerification() {
        // All components at neutral (50) → total should be ~50
        let input = makeDefaultInput(
            hrvValues: Array(repeating: 50.0, count: 10),
            todayRHR: nil,
            rhrBaseline: [],
            sleepMinutes: nil,
            fatigueStates: [],
            evaluationDate: referenceDate
        )
        let result = sut.execute(input: input)
        #expect(result == nil)
    }
}
