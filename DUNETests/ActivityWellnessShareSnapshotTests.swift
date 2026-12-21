import Foundation
import Testing
@testable import DUNE

@Suite("Activity and wellness share snapshots")
struct ActivityWellnessShareSnapshotTests {
    private let day = Date(timeIntervalSince1970: 1_766_016_000)

    @Test("Wellness keeps only measured component scores")
    func wellnessComponentScores() {
        let share = HeroShareSnapshot.wellness(.init(score: 40, conditionScore: 0, postureScore: 90))
        #expect(share.componentScores == [
            .init(component: .condition, score: 0),
            .init(component: .posture, score: 90),
        ])
    }

    @Test("Calibrating readiness omits component scores")
    func calibratingReadiness() {
        let components = TrainingReadiness.Components(hrvScore: 25, rhrScore: 18,
                                                      sleepScore: 20, fatigueScore: 11, trendBonus: 0)
        let score = TrainingReadiness(score: 74, components: components, isCalibrating: true)
        let share = HeroShareSnapshot.readiness(score, sleepAvailable: true, recoveryAvailable: true)
        #expect(share.componentScores.isEmpty)
    }

    @Test("Observed zero workout load is shareable")
    func observedZeroLoad() {
        let source = DailyWorkoutLoadService.Snapshot(
            total: .noWorkouts, visibility: .observed, contributions: [], baselineDays: 0,
            baselineMedian: nil, recovery: nil, range: nil
        )

        let share = HeroShareSnapshot.workoutLoad(source, day: day)

        #expect(share?.metric == .workoutLoad)
        #expect(share?.value == 0)
        #expect(share?.displayValue == "0")
        #expect(share?.isPartial == false)
        #expect(share?.date == day)
    }

    @Test("Partial workout load keeps its actual value and range")
    func partialLoad() {
        let source = DailyWorkoutLoadService.Snapshot(
            total: .partial(12.5), visibility: .observed, contributions: [], baselineDays: 7,
            baselineMedian: 20, recovery: nil, range: 10...30
        )

        let share = HeroShareSnapshot.workoutLoad(source, day: day)

        #expect(share?.value == 13)
        #expect(share?.displayValue == 12.5.formattedWithSeparator(fractionDigits: 1))
        #expect(share?.isPartial == true)
        #expect(share?.evidence == .range(lower: 10, upper: 30, maximum: 30, value: 12.5))
    }

    @Test("Missing and unobserved workout loads have no share snapshot")
    func missingLoad() {
        let missing = DailyWorkoutLoadService.Snapshot(
            total: .missingIntensity, visibility: .observed, contributions: [], baselineDays: 0,
            baselineMedian: nil, recovery: nil, range: nil
        )
        let unobserved = DailyWorkoutLoadService.Snapshot(
            total: .noWorkouts, visibility: .unconfirmed, contributions: [], baselineDays: 0,
            baselineMedian: nil, recovery: nil, range: nil
        )

        #expect(HeroShareSnapshot.workoutLoad(missing, day: day) == nil)
        #expect(HeroShareSnapshot.workoutLoad(unobserved, day: day) == nil)
    }

    @Test("Known partial load remains shareable when additional records cannot be read")
    func partialWithUnconfirmedAccess() {
        let source = DailyWorkoutLoadService.Snapshot(
            total: .partial(12.5), visibility: .unconfirmed, contributions: [], baselineDays: 7,
            baselineMedian: 20, recovery: nil, range: 10...30
        )
        let share = HeroShareSnapshot.workoutLoad(source, day: day)
        #expect(share?.isPartial == true)
        #expect(share?.footerNote == String(localized: "Apple Health workout access is unconfirmed"))
        #expect(share?.displayValue == 12.5.formattedWithSeparator(fractionDigits: 1))
    }

    @Test("Tonight sleep retains predicted score and confidence")
    func tonightSleep() {
        let prediction = SleepQualityPrediction(predictedScore: 78, confidence: .low)

        let share = HeroShareSnapshot.tonightSleep(prediction, day: day)

        #expect(share.metric == .tonightSleep)
        #expect(share.value == 78)
        #expect(share.evidence == .meter(value: 78))
        #expect(share.status == prediction.outlook.displayName)
        #expect(share.footerNote == prediction.confidence.displayName)
    }

    @Test("Body age exports only a beta estimate and observed-day count")
    func bodyAge() {
        let days = (0..<14).map { offset in
            WellnessBodyAgeExperiment.Day(
                date: Calendar.current.date(byAdding: .day, value: offset, to: day)!,
                restingBPM: offset < 7 ? 65 : nil,
                sleepMinutes: offset >= 7 ? 450 : nil
            )
        }
        let result = WellnessBodyAgeExperiment(chronologicalAge: 43, days: days)

        let share = HeroShareSnapshot.bodyAge(result, day: day)

        #expect(result.estimate != nil)
        #expect(share?.metric == .bodyAge)
        #expect(share?.value == result.estimate)
        #expect(share?.bodyAgeCoverageCount == 14)
        #expect(share?.isPartial == true)
        #expect(share?.footerNote == String(localized: "Beta"))
        #expect(share?.evidence == .facts([
            .init(title: String(localized: "14 completed days"),
                  value: "\(14.formatted()) / \(14.formatted())"),
            .init(title: String(localized: "Contributing Factors"), value: result.factors.count.formatted()),
        ]))
        #expect(share?.status != String(localized: "Chronological Age"))
    }

    @Test("Body age without an estimate has no share snapshot")
    func missingBodyAge() {
        let result = WellnessBodyAgeExperiment(chronologicalAge: nil, days: [])

        #expect(HeroShareSnapshot.bodyAge(result, day: day) == nil)
    }
}
